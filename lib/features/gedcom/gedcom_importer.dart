import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/run_computation.dart'
    if (dart.library.html) '../../core/utils/run_computation_stub.dart';
import '../../data/database/app_database.dart';
import '../../data/models/ancestry_dag.dart';
import '../../data/models/duplicate_scoring.dart';
import '../../data/models/person_projection.dart';
import '../../data/models/relationship_edges.dart';
import '../../data/models/tree_visibility_scope.dart';
import '../../data/repositories/genealogy_repository.dart';
import '../../data/repositories/relationship_repository.dart';
import '../integrity/chronology_validator.dart';
import '../integrity/genealogy_date.dart';
import 'gedcom_parser.dart';

class QuarantinedParentage {
  const QuarantinedParentage(
    this.familyId,
    this.childId,
    this.parentIds,
    this.reason,
  );
  final String familyId;
  final String childId;
  final List<String> parentIds;
  final String reason;
}

class UnsafeMergeCandidate {
  const UnsafeMergeCandidate(this.firstId, this.secondId);
  final String firstId;
  final String secondId;
}

class GedcomImportReport {
  const GedcomImportReport({
    required this.people,
    required this.families,
    required this.childLinks,
    this.notes = 0,
    this.sources = 0,
    this.duplicateMarkers = 0,
    this.warnings = const [],
    this.quarantinedCyclicEdges = const [],
    this.chronologyWarnings = const [],
    this.unsafeMergeCandidates = const [],
    this.personIds = const {},
    this.familyIds = const {},
  });
  final int people, families, childLinks, notes, sources, duplicateMarkers;
  final List<String> warnings;
  final List<QuarantinedParentage> quarantinedCyclicEdges;
  final List<ChronologyWarning> chronologyWarnings;
  final List<UnsafeMergeCandidate> unsafeMergeCandidates;
  final Map<String, String> personIds, familyIds;
  bool get hasWarnings =>
      warnings.isNotEmpty ||
      quarantinedCyclicEdges.isNotEmpty ||
      chronologyWarnings.isNotEmpty ||
      unsafeMergeCandidates.isNotEmpty;
}

/// Compatibility for the import notifier and existing clients.
typedef GedcomImportResult = GedcomImportReport;
typedef GedcomDateResult = GenealogyDate;

class GedcomImporter {
  GedcomImporter(this._db, {this.scope = TreeVisibilityScope.owner});
  final AppDatabase _db;
  final TreeVisibilityScope scope;
  static const _uuid = Uuid();

  Future<GedcomImportReport> importBytes(
    List<int> bytes,
    String treeId, {
    String? batchId,
  }) async {
    // Decoding and parsing are pure CPU proportional to the file size, so
    // they run off the UI isolate.
    final nodes = await GedcomParser.parseBytes(bytes);
    return importGedcom(nodes, treeId, batchId: batchId);
  }

  /// Fresh batch namespaces deliberately retain overlapping imports for review.
  /// Supplying a batchId makes xref UUID mapping reproducible; replaying a used
  /// batchId fails atomically instead of silently overwriting/ignoring records.
  Future<GedcomImportReport> importGedcom(
    List<GedcomNode> nodes,
    String treeId, {
    String? batchId,
  }) async {
    requireEditorScope(scope);
    final namespace = _uuid.v5(
      Namespace.url.value,
      '$treeId:${batchId ?? _uuid.v4()}',
    );
    String id(String key) => _uuid.v5(namespace, key);
    final warnings = <String>[];
    final records = <String, GedcomNode>{};
    final personIds = <String, String>{}, familyIds = <String, String>{};
    final xref = RegExp(r'^@[^@\s]+@$');
    for (final node in nodes) {
      if (node.id == null) {
        if (node.tag == 'INDI' || node.tag == 'FAM') {
          warnings.add('Skipped ${node.tag} without a cross-reference id.');
        }
        continue;
      }
      if (!xref.hasMatch(node.id!)) {
        warnings.add('Skipped malformed cross-reference ${node.id}.');
        continue;
      }
      if (records.containsKey(node.id)) {
        warnings.add('Skipped duplicate cross-reference ${node.id}.');
        continue;
      }
      records[node.id!] = node;
      if (node.tag == 'INDI') personIds[node.id!] = id('INDI:${node.id}');
      if (node.tag == 'FAM') familyIds[node.id!] = id('FAM:${node.id}');
    }
    if (personIds.isEmpty && familyIds.isEmpty) {
      throw const FormatException('No GEDCOM records (INDI/FAM) were found.');
    }
    String? resolvePerson(String? ref) {
      if (ref == null) return null;
      final value = personIds[ref];
      if (value == null) warnings.add('Dangling INDI reference $ref.');
      return value;
    }

    String text(GedcomNode node, [Set<String> seen = const {}]) {
      final value = node.value ?? '';
      if (xref.hasMatch(value)) {
        final record = records[value];
        if (record == null || seen.contains(value) || seen.length >= 128) {
          warnings.add('Dangling or circular ${node.tag} reference $value.');
          return value;
        }
        return [
          text(record, {...seen, value}),
          ...record.children
              .where((c) => c.tag != 'CONT' && c.tag != 'CONC')
              .map((c) => '${c.tag}: ${text(c, {...seen, value})}'),
        ].where((s) => s.isNotEmpty).join('\n');
      }
      return value;
    }

    // Audit all pointer fields, not only those we can map to schema 15 columns.
    final pending = [...nodes];
    while (pending.isNotEmpty) {
      final node = pending.removeLast();
      pending.addAll(node.children);
      if (xref.hasMatch(node.value ?? '') && !records.containsKey(node.value)) {
        warnings.add('Dangling ${node.tag} reference ${node.value}.');
      }
    }
    return _db.transaction(() async {
      final repository = GenealogyRepository(_db, scope: scope);
      final relationships = RelationshipRepository(_db);
      final existing = await repository.getPeopleByTree(treeId);
      final existingIds = existing.map((p) => p.id).toSet();
      final now = DateTime.now();
      GenealogyDate parseDate(String? value) {
        final date = GenealogyDate.parse(value);
        if (value != null && value.trim().isNotEmpty && date.date == null) {
          warnings.add('Unparsed date retained verbatim: $value.');
        }
        return date;
      }

      var noteCount = 0,
          sourceCount = 0,
          markerCount = 0,
          linkCount = 0,
          familyCount = 0;
      var noteIndex = 0;
      Future<void> note(
        String personId,
        String value, {
        bool source = false,
      }) async {
        await _db
            .into(_db.researchNotes)
            .insert(
              ResearchNotesCompanion.insert(
                id: id('note:${noteIndex++}'),
                personId: Value(personId),
                noteText: value,
                createdAt: now,
              ),
            );
        if (source) {
          sourceCount++;
        } else {
          noteCount++;
        }
      }

      for (final entry in personIds.entries) {
        final node = records[entry.key]!;
        final name = node.getChild('NAME');
        final parts = (name == null ? '' : text(name)).split('/');
        final birth = node.getChild('BIRT'), death = node.getChild('DEAT');
        final bd = parseDate(birth?.getChild('DATE')?.value);
        final dd = parseDate(death?.getChild('DATE')?.value);
        final uid = node.getChild('_UID')?.value;
        await _db
            .into(_db.genealogyPersons)
            .insert(
              GenealogyPersonsCompanion.insert(
                id: entry.value,
                uuid: uid?.isNotEmpty == true ? uid! : entry.value,
                treeId: treeId,
                firstName:
                    name?.getChild('GIVN')?.value ??
                    (parts.first.trim().isEmpty
                        ? 'Unknown'
                        : parts.first.trim()),
                lastName: Value(
                  name?.getChild('SURN')?.value ??
                      (parts.length > 1 ? parts[1].trim() : null),
                ),
                suffix: Value(parts.length > 2 ? parts[2].trim() : null),
                gender: switch (node.getChild('SEX')?.value?.toUpperCase()) {
                  'M' => 'male',
                  'F' => 'female',
                  _ => 'unknown',
                },
                birthDate: Value(_localDate(bd.date)),
                birthDateQualifier: Value(bd.qualifier),
                birthPlace: Value(
                  birth?.getChild('PLAC') == null
                      ? null
                      : text(birth!.getChild('PLAC')!),
                ),
                deathDate: Value(_localDate(dd.date)),
                deathDateQualifier: Value(dd.qualifier),
                deathPlace: Value(
                  death?.getChild('PLAC') == null
                      ? null
                      : text(death!.getChild('PLAC')!),
                ),
                // A DEAT asserts death; BURI/CREM remain event evidence, not explicit flags.
                isLiving: Value(death == null),
                notes: Value(
                  node.children
                      .where((c) => c.tag == 'NOTE' || c.tag == 'SNOTE')
                      .map(text)
                      .join('\n')
                      .nullIfEmpty,
                ),
                isPrivate: Value(
                  node.getChild('RESN')?.value?.toLowerCase() == 'confidential',
                ),
                privacyLevel: Value(node.getChild('RESN') == null ? 0 : 1),
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
        for (final event in node.children.where(
          (c) => const {'DEAT', 'BURI', 'CREM'}.contains(c.tag),
        )) {
          final date = event.getChild('DATE')?.value;
          await _db
              .into(_db.events)
              .insert(
                EventsCompanion.insert(
                  id: id('event:${entry.key}:${node.children.indexOf(event)}'),
                  personId: entry.value,
                  eventType: event.tag,
                  dateDisplay: Value(date),
                  place: Value(
                    event.getChild('PLAC') == null
                        ? null
                        : text(event.getChild('PLAC')!),
                  ),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
        final todo = [...node.children];
        while (todo.isNotEmpty) {
          final item = todo.removeLast();
          todo.addAll(item.children);
          if (const {
            'NOTE',
            'SNOTE',
            'SOUR',
            '_UID',
            'REFN',
            'AFN',
          }.contains(item.tag)) {
            final details = [
              text(item),
              ...item.children.map((c) => '${c.tag}: ${text(c)}'),
            ].join('\n');
            await note(
              entry.value,
              '[GEDCOM ${item.tag}] $details',
              source: item.tag == 'SOUR',
            );
          }
        }
        await note(
          entry.value,
          '[GEDCOM XREF] ${entry.key}; batch $namespace; tree $treeId',
        );
      }
      final people = await repository.getPeopleByTree(treeId);
      final byId = {for (final p in people) p.id: p};
      final dag = AncestryDag();
      final existingEdges = await relationships.getParentChildRelationships(
        treeId,
      );
      for (final edge in existingEdges) {
        dag.children.putIfAbsent(edge.parentId, () => {}).add(edge.childId);
      }
      if (!dag.isAcyclic) {
        warnings.add('Target tree already contains an ancestry cycle.');
      }
      final planned =
          <
            ({
              String familyId,
              String childId,
              List<String> parents,
              String type,
            })
          >[];
      final actualFamilyIds = <String, String>{};
      final pairs = <String, String>{};
      final seenLinks = <String>{};
      for (final entry in familyIds.entries) {
        final node = records[entry.key]!;
        final partners = [
          resolvePerson(node.getChild('HUSB')?.value),
          resolvePerson(node.getChild('WIFE')?.value),
        ].whereType<String>().toSet().toList();
        if (partners.isEmpty) {
          warnings.add('Skipped parentless family ${entry.key}.');
          continue;
        }
        String? husband, wife;
        if (partners.length == 2) {
          final slots = canonicalPartnerSlots(
            firstId: partners[0],
            firstGender: byId[partners[0]]!.gender,
            secondId: partners[1],
            secondGender: byId[partners[1]]!.gender,
          );
          husband = slots.husbandId;
          wife = slots.wifeId;
        } else if (isFemaleGender(byId[partners.single]!.gender)) {
          wife = partners.single;
        } else {
          husband = partners.single;
        }
        final pair = '$husband|$wife';
        final familyId = pairs[pair] ?? entry.value;
        actualFamilyIds[entry.key] = familyId;
        final marriage = node.getChild('MARR'), divorce = node.getChild('DIV');
        final md = parseDate(marriage?.getChild('DATE')?.value);
        final dv = parseDate(divorce?.getChild('DATE')?.value);
        if (!pairs.containsKey(pair)) {
          await _db
              .into(_db.familiesV2)
              .insert(
                FamiliesV2Companion.insert(
                  id: familyId,
                  treeId: treeId,
                  husbandId: Value(husband),
                  wifeId: Value(wife),
                  marriageDate: Value(_localDate(md.date)),
                  marriageDateQualifier: Value(md.qualifier),
                  marriagePlace: Value(
                    marriage?.getChild('PLAC') == null
                        ? null
                        : text(marriage!.getChild('PLAC')!),
                  ),
                  divorceDate: Value(_localDate(dv.date)),
                  divorceDateQualifier: Value(dv.qualifier),
                  divorcePlace: Value(
                    divorce?.getChild('PLAC') == null
                        ? null
                        : text(divorce!.getChild('PLAC')!),
                  ),
                  notes: Value(
                    node.getChildren('NOTE').map(text).join('\n').nullIfEmpty,
                  ),
                ),
              );
          pairs[pair] = familyId;
          familyCount++;
        } else {
          warnings.add(
            'Coalesced repeated partner pair ${entry.key} into $familyId.',
          );
          for (final parent in partners) {
            await note(
              parent,
              '[GEDCOM FAM ${entry.key}] ${_recordText(node)}',
            );
          }
        }
        for (final parent in partners) {
          for (final source in node.getChildren('SOUR')) {
            await note(
              parent,
              '[GEDCOM FAM SOUR] ${text(source)}',
              source: true,
            );
          }
        }
        final children = [...node.getChildren('CHIL')];
        // Tolerate missing reciprocal FAM/CHIL entries by consulting INDI/FAMC.
        for (final person in personIds.keys) {
          if (records[person]!
                  .getChildren('FAMC')
                  .any((c) => c.value == entry.key) &&
              !children.any((c) => c.value == person)) {
            children.add(GedcomNode(level: 1, tag: 'CHIL', value: person));
          }
        }
        for (final childNode in children) {
          final child = resolvePerson(childNode.value);
          if (child == null || !seenLinks.add('$familyId:$child')) continue;
          final individual = records[childNode.value];
          String? pedigree = childNode.getChild('PEDI')?.value;
          for (final famc
              in individual?.getChildren('FAMC') ?? <GedcomNode>[]) {
            if (famc.value == entry.key) {
              pedigree ??= famc.getChild('PEDI')?.value;
            }
          }
          pedigree ??= individual?.getChild('PEDI')?.value;
          final type = switch (pedigree?.toLowerCase()) {
            null || 'birth' || 'biological' => 'biological',
            'adopted' => 'adopted',
            'foster' => 'foster',
            'step' => 'step',
            _ => 'unknown',
          };
          planned.add((
            familyId: familyId,
            childId: child,
            parents: partners,
            type: type,
          ));
        }
      }
      final quarantine = <QuarantinedParentage>[];
      final accepted =
          <
            ({
              String familyId,
              String childId,
              List<String> parents,
              String type,
            })
          >[];
      for (final edge in planned) {
        if (!dag.tryAddAll(edge.parents, edge.childId)) {
          quarantine.add(
            QuarantinedParentage(
              edge.familyId,
              edge.childId,
              List.unmodifiable(edge.parents),
              'Ancestry cycle',
            ),
          );
        } else {
          accepted.add(edge);
        }
      }
      if (!dag.isAcyclic) {
        warnings.add(
          'Topological pre-check found an existing cycle; new edges still require transactional validation.',
        );
      }
      for (final edge in accepted) {
        try {
          for (final parent in edge.parents) {
            await relationships.assertParentageCreatesNoCycleInTransaction(
              treeId: treeId,
              parentId: parent,
              childId: edge.childId,
            );
          }
        } on StateError catch (error) {
          quarantine.add(
            QuarantinedParentage(
              edge.familyId,
              edge.childId,
              List.unmodifiable(edge.parents),
              error.message.toString(),
            ),
          );
          continue;
        } on ArgumentError catch (error) {
          quarantine.add(
            QuarantinedParentage(
              edge.familyId,
              edge.childId,
              List.unmodifiable(edge.parents),
              error.message.toString(),
            ),
          );
          continue;
        }
        await _db
            .into(_db.familyChildrenV2)
            .insert(
              FamilyChildrenV2Companion.insert(
                id: id('child:${edge.familyId}:${edge.childId}'),
                familyId: edge.familyId,
                childId: edge.childId,
                relationshipType: Value(edge.type),
              ),
            );
        linkCount++;
      }
      final finalEdges = await relationships.getParentChildRelationships(
        treeId,
      );
      final finalDag = AncestryDag();
      for (final edge in finalEdges) {
        finalDag.children
            .putIfAbsent(edge.parentId, () => {})
            .add(edge.childId);
      }
      // Parent and partner name contexts, one pass each over the edge and
      // family lists instead of a full scan per person.
      String normalizedNameOf(GenealogyPerson person) => normalizeDuplicateName(
        '${person.firstName} ${person.lastName ?? ''}',
      );
      final parentNameContexts = <String, Set<String>>{};
      for (final edge in finalEdges) {
        final parent = byId[edge.parentId];
        if (parent == null) continue;
        parentNameContexts
            .putIfAbsent(edge.childId, () => <String>{})
            .add(normalizedNameOf(parent));
      }
      final families =
          await (_db.select(_db.familiesV2)..where(
                (f) => f.treeId.equals(treeId) & f.isDeleted.equals(false),
              ))
              .get();
      final partnerNameContexts = <String, Set<String>>{};
      for (final family in families) {
        final husbandId = family.husbandId;
        final wifeId = family.wifeId;
        if (husbandId == null || wifeId == null) continue;
        final husband = byId[husbandId];
        final wife = byId[wifeId];
        if (husband == null || wife == null) continue;
        partnerNameContexts
            .putIfAbsent(husbandId, () => <String>{})
            .add(normalizedNameOf(wife));
        partnerNameContexts
            .putIfAbsent(wifeId, () => <String>{})
            .add(normalizedNameOf(husband));
      }
      // Score the imported records against everyone off the UI isolate; the
      // transaction stays open and only the marker writes touch the database.
      final importedIds = personIds.values.toSet();
      final markerPlans = await _planDuplicateMarkersInBackground(
        people: people,
        importedIds: importedIds,
        existingIds: existingIds,
        parentNameContexts: parentNameContexts,
        partnerNameContexts: partnerNameContexts,
        ancestry: finalDag,
      );
      final unsafe = <UnsafeMergeCandidate>[];
      for (final plan in markerPlans) {
        if (!plan.mergeSafe) {
          unsafe.add(UnsafeMergeCandidate(plan.personId, plan.otherId));
        }
        await repository.markAsDuplicate(
          treeId: treeId,
          sourceId: plan.personId,
          targetId: plan.otherId,
          reason: plan.reason,
        );
        markerCount++;
      }
      final chronology =
          validateChronology(
                people: byId,
                parentage: finalEdges,
                families: families,
              )
              .where(
                (w) =>
                    personIds.values.contains(w.personId) ||
                    personIds.values.contains(w.relatedPersonId) ||
                    actualFamilyIds.values.contains(w.familyId),
              )
              .toList();
      return GedcomImportReport(
        people: personIds.length,
        families: familyCount,
        childLinks: linkCount,
        notes: noteCount,
        sources: sourceCount,
        duplicateMarkers: markerCount,
        warnings: List.unmodifiable(warnings.toSet()),
        quarantinedCyclicEdges: List.unmodifiable(quarantine),
        chronologyWarnings: List.unmodifiable(chronology),
        unsafeMergeCandidates: List.unmodifiable(unsafe),
        personIds: Map.unmodifiable(personIds),
        familyIds: Map.unmodifiable(actualFamilyIds),
      );
    });
  }

  // Drift's existing date-only fields use local midnight, not UTC instants.
  static DateTime? _localDate(DateTime? date) =>
      date == null ? null : DateTime(date.year, date.month, date.day);

  static String _recordText(GedcomNode node) {
    final pending = [node];
    final parts = <String>[];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      parts.add('${current.tag} ${current.value ?? ''}');
      pending.addAll(current.children.reversed);
    }
    return parts.join('\n');
  }
}

class _DuplicateMarkerPlan {
  const _DuplicateMarkerPlan({
    required this.personId,
    required this.otherId,
    required this.reason,
    required this.mergeSafe,
  });

  /// The imported record of the pair.
  final String personId;

  /// The record it resembles.
  final String otherId;

  /// The review reason stored on the marker.
  final String reason;

  /// Whether an ancestry path connects the two, which blocks the merge.
  final bool mergeSafe;
}

/// Runs [_planDuplicateMarkers] on a background isolate.
///
/// The isolate closure MUST be created here, in a top-level function: a
/// closure created inside `importGedcom` would capture the enclosing context,
/// which includes the importer and its live database handle — unsendable
/// across isolates.
Future<List<_DuplicateMarkerPlan>> _planDuplicateMarkersInBackground({
  required List<GenealogyPerson> people,
  required Set<String> importedIds,
  required Set<String> existingIds,
  required Map<String, Set<String>> parentNameContexts,
  required Map<String, Set<String>> partnerNameContexts,
  required AncestryDag ancestry,
}) {
  return runComputation(
    () => _planDuplicateMarkers(
      people: people,
      importedIds: importedIds,
      existingIds: existingIds,
      parentNameContexts: parentNameContexts,
      partnerNameContexts: partnerNameContexts,
      ancestry: ancestry,
    ),
  );
}

/// Scores the imported records against everyone in the tree and builds the
/// duplicate markers to write.
///
/// Pure — no database or Flutter state — so it can run off the UI isolate
/// while the import transaction stays open. Only pairs touching an imported
/// record are considered; the shared parent/partner name counts feed both the
/// score and the recorded reason.
List<_DuplicateMarkerPlan> _planDuplicateMarkers({
  required List<GenealogyPerson> people,
  required Set<String> importedIds,
  required Set<String> existingIds,
  required Map<String, Set<String>> parentNameContexts,
  required Map<String, Set<String>> partnerNameContexts,
  required AncestryDag ancestry,
}) {
  final plans = <_DuplicateMarkerPlan>[];
  for (final candidate in findDuplicateCandidates(
    people,
    anchorIds: importedIds,
    parentNameContexts: parentNameContexts,
    partnerNameContexts: partnerNameContexts,
  )) {
    final primaryImported = importedIds.contains(candidate.primary.id);
    final personId = primaryImported
        ? candidate.primary.id
        : candidate.duplicate.id;
    final otherId = primaryImported
        ? candidate.duplicate.id
        : candidate.primary.id;
    final sharedParents = sharedNameCount(
      parentNameContexts[personId],
      parentNameContexts[otherId],
    );
    final sharedPartners = sharedNameCount(
      partnerNameContexts[personId],
      partnerNameContexts[otherId],
    );
    final mergeSafe = ancestry.canMerge(personId, otherId);
    plans.add(
      _DuplicateMarkerPlan(
        personId: personId,
        otherId: otherId,
        mergeSafe: mergeSafe,
        reason:
            'GEDCOM score ${candidate.score}: ${candidate.reason}; '
            '$sharedParents shared parent names; $sharedPartners shared partner names; '
            '${existingIds.contains(otherId) ? 'existing record' : 'imported record'}'
            '${mergeSafe ? '' : '; MERGE BLOCKED: ancestry path'}',
      ),
    );
  }
  return plans;
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
