import 'dart:async';

import 'package:drift/drift.dart';
import 'package:rxdart/rxdart.dart';

import '../../core/utils/id_generator.dart';
import '../../features/people/person_relationship_models.dart';
import '../database/app_database.dart';
import '../database/daos/genealogy_person_dao.dart';
import '../database/daos/relationship_dao.dart';
import '../models/family_graph.dart';
import '../models/relationship_edges.dart';

class RelationshipRepository {
  RelationshipRepository(this._database);

  final AppDatabase _database;

  RelationshipDao get _relationshipDao => RelationshipDao(_database);
  GenealogyPersonDao get _personDao => _database.genealogyPersonDao;

  /// Records [parentId] as a parent of [childId].
  ///
  /// Domain rules:
  ///  * a person cannot be their own parent;
  ///  * both people must exist and be live (not deleted);
  ///  * both people must belong to [treeId];
  ///  * the link must not create an ancestry cycle ([childId] already being an
  ///    ancestor of [parentId] is refused — see
  ///    [assertParentageCreatesNoCycleInTransaction]);
  ///  * a `biological` parentage must be chronologically plausible: a known
  ///    birth date of the parent has to precede the child's (other
  ///    relationship types are exempt — a step-parent can be younger);
  ///  * a child cannot be linked twice into the same family (the existing row is
  ///    restored instead of duplicated — `UNIQUE(family_id, child_id)`);
  ///  * a child cannot acquire the same parent through a second family.
  ///
  /// When [parentId] already belongs to exactly one family the child joins it;
  /// with no family a single-parent family is created. A parent with **several**
  /// families is ambiguous, so the caller must name the family with [familyId]
  /// instead of the repository picking one.
  ///
  /// [relationshipType] records how the parentage works — `biological`
  /// (default), `adopted`, `foster`, `step`. The model and this API support
  /// them; the app has no screen for choosing one yet.
  Future<void> addParentChildRelationship({
    required String treeId,
    required String parentId,
    required String childId,
    String? familyId,
    String relationshipType = 'biological',
  }) async {
    await _database.transaction(() async {
      await addParentChildRelationshipInTransaction(
        treeId: treeId,
        parentId: parentId,
        childId: childId,
        familyId: familyId,
        relationshipType: relationshipType,
      );
    });
  }

  /// Transaction-aware primitive behind [addParentChildRelationship].
  ///
  /// Performs exactly the same validation and writes, but joins the caller's
  /// transaction instead of starting its own. Composite application operations
  /// (see `PersonSaveService`) call this inside their single outer transaction
  /// so the whole logical operation commits or rolls back together. It must
  /// NOT be called outside a transaction by UI code; use the public method for
  /// standalone operations.
  Future<void> addParentChildRelationshipInTransaction({
    required String treeId,
    required String parentId,
    required String childId,
    String? familyId,
    String relationshipType = 'biological',
  }) async {
    if (parentId == childId) {
      throw ArgumentError('A person cannot be their own parent.');
    }

    final parent = await _personDao.getPersonById(parentId);
    if (parent == null || parent.isDeleted) {
      throw ArgumentError('Parent person not found: $parentId');
    }
    final child = await _personDao.getPersonById(childId);
    if (child == null || child.isDeleted) {
      throw ArgumentError('Child person not found: $childId');
    }
    if (parent.treeId != treeId || child.treeId != treeId) {
      throw ArgumentError(
        'Both people must belong to tree $treeId '
        '(parent: ${parent.treeId}, child: ${child.treeId}).',
      );
    }

    await assertParentageCreatesNoCycleInTransaction(
      treeId: treeId,
      parentId: parentId,
      childId: childId,
    );

    if (relationshipType == 'biological') {
      _assertPlausibleBiologicalParentage(parent, child);
    }

    final targetFamilyId = familyId ?? await _familyForNewChild(treeId, parent);
    final targetFamily = await _personDao.getFamilyById(targetFamilyId);
    if (targetFamily == null || targetFamily.isDeleted) {
      throw ArgumentError('Family not found: $targetFamilyId');
    }
    if (targetFamily.treeId != treeId) {
      throw ArgumentError(
        'Family $targetFamilyId belongs to tree ${targetFamily.treeId}, '
        'not to $treeId.',
      );
    }

    final existing = await _personDao.getFamilyChildLink(
      targetFamilyId,
      childId,
    );
    if (existing != null) {
      if (existing.isDeleted) {
        await _personDao.restoreFamilyChild(existing.id, DateTime.now());
      }
      return;
    }

    await _assertParentNotAlreadyLinked(
      childId: childId,
      targetFamily: targetFamily,
    );

    final now = DateTime.now();
    await _personDao.createFamilyChild(
      FamilyChildrenV2Companion.insert(
        id: IdGenerator.newId(),
        familyId: targetFamilyId,
        childId: childId,
        relationshipType: Value(relationshipType),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  /// Refuses a parentage that would make [childId] their own ancestor.
  ///
  /// Adding [parentId] as a parent of [childId] creates a cycle exactly when
  /// [childId] already is an ancestor of [parentId]. The check walks the live
  /// parentage edges of [treeId] upward from [parentId] and fails when it
  /// reaches [childId]. Runs against the caller's transaction so it sees the
  /// links written earlier in the same composite operation.
  Future<void> assertParentageCreatesNoCycleInTransaction({
    required String treeId,
    required String parentId,
    required String childId,
  }) async {
    if (parentId == childId) {
      throw ArgumentError('A person cannot be their own parent.');
    }

    final families = await (_database.select(
      _database.familiesV2,
    )..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false))).get();
    if (families.isEmpty) return;

    final parentIdsByFamily = <String, List<String>>{
      for (final family in families)
        family.id: [
          if (family.husbandId != null) family.husbandId!,
          if (family.wifeId != null) family.wifeId!,
        ],
    };
    final childLinks =
        await (_database.select(_database.familyChildrenV2)..where(
              (t) =>
                  t.familyId.isIn(families.map((f) => f.id).toList()) &
                  t.isDeleted.equals(false),
            ))
            .get();

    final parentIdsByChild = <String, Set<String>>{};
    for (final link in childLinks) {
      final parents = parentIdsByFamily[link.familyId];
      if (parents == null || parents.isEmpty) continue;
      parentIdsByChild
          .putIfAbsent(link.childId, () => <String>{})
          .addAll(parents);
    }

    final visited = <String>{parentId};
    final queue = <String>[parentId];
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final ancestor in parentIdsByChild[current] ?? const <String>{}) {
        if (ancestor == childId) {
          throw StateError(
            'Cannot add $parentId as a parent of $childId: $childId is '
            'already an ancestor of $parentId, so this link would create a '
            'cycle in the family graph.',
          );
        }
        if (visited.add(ancestor)) queue.add(ancestor);
      }
    }
  }

  /// Identifying ancestors with descendants collapses a path into a cycle.
  /// Use the same transactional reachability guard in both directions.
  Future<void> assertMergeCreatesNoCycleInTransaction({
    required String treeId,
    required String firstId,
    required String secondId,
  }) async {
    await assertParentageCreatesNoCycleInTransaction(
      treeId: treeId,
      parentId: firstId,
      childId: secondId,
    );
    await assertParentageCreatesNoCycleInTransaction(
      treeId: treeId,
      parentId: secondId,
      childId: firstId,
    );
  }

  /// A biological parent must be born before the child. Unknown dates pass —
  /// the check only guards against recordable contradictions.
  void _assertPlausibleBiologicalParentage(
    GenealogyPerson parent,
    GenealogyPerson child,
  ) {
    final parentBirth = parent.birthDate;
    final childBirth = child.birthDate;
    if (parentBirth == null || childBirth == null) return;
    if (!parentBirth.isBefore(childBirth)) {
      throw ArgumentError(
        'Cannot record ${parent.firstName} as a biological parent of '
        '${child.firstName}: the parent\'s birth date '
        '(${_formatDay(parentBirth)}) is not before the child\'s '
        '(${_formatDay(childBirth)}). Record the parentage with a different '
        'relationship type if this is a step, foster or adoptive link.',
      );
    }
  }

  static String _formatDay(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Refuses a parentage that already exists through a different family, so the
  /// same parent cannot appear twice for one child.
  Future<void> _assertParentNotAlreadyLinked({
    required String childId,
    required FamiliesV2Data targetFamily,
  }) async {
    final targetPartnerIds = [
      if (targetFamily.husbandId != null) targetFamily.husbandId!,
      if (targetFamily.wifeId != null) targetFamily.wifeId!,
    ];
    if (targetPartnerIds.isEmpty) return;

    final links =
        await (_database.select(_database.familyChildrenV2)..where(
              (t) => t.childId.equals(childId) & t.isDeleted.equals(false),
            ))
            .get();

    for (final link in links) {
      if (link.familyId == targetFamily.id) continue;
      final otherFamily = await _personDao.getFamilyById(link.familyId);
      if (otherFamily == null || otherFamily.isDeleted) continue;
      for (final partnerId in [otherFamily.husbandId, otherFamily.wifeId]) {
        if (partnerId != null && targetPartnerIds.contains(partnerId)) {
          throw StateError(
            'Person $partnerId is already a parent of $childId through family '
            '${otherFamily.id}. The same parent cannot be recorded twice for one '
            'child.',
          );
        }
      }
    }
  }

  /// Resolves which family a new child of [parent] belongs to.
  Future<String> _familyForNewChild(
    String treeId,
    GenealogyPerson parent,
  ) async {
    final families = await _personDao.getFamiliesForPerson(parent.id);
    if (families.isEmpty) {
      return _createSingleParentFamily(treeId, parent);
    }
    if (families.length == 1) {
      return families.single.id;
    }
    throw StateError(
      '${parent.firstName} belongs to ${families.length} families, so the '
      'child cannot be attached unambiguously. Pass familyId explicitly.',
    );
  }

  /// Records a partnership between two people.
  ///
  /// Domain rules:
  ///  * a person cannot be their own partner;
  ///  * both people must exist and be live;
  ///  * the pair is stored **canonically** — when the two records have different
  ///    genders the one recorded as female takes the `wife` slot (the tree views
  ///    label the slots), and otherwise the pair is ordered by id. That makes the
  ///    stored pair independent of argument order, so
  ///    `UNIQUE(husband_id, wife_id)` really does prevent the same couple twice;
  ///  * re-adding an existing partnership is a no-op;
  ///  * a further partnership for someone who already has one is allowed:
  ///    remarriage and multiple families are part of the domain.
  ///
  /// Gender is used only to choose a display slot. Same-sex couples and people
  /// with an unknown gender are supported; nothing here requires a male and a
  /// female partner.
  Future<void> addSpouseRelationship({
    required String treeId,
    required String personAId,
    required String personBId,
    bool isPrimary = false,
  }) async {
    await _database.transaction(() async {
      await addSpouseRelationshipInTransaction(
        treeId: treeId,
        personAId: personAId,
        personBId: personBId,
        isPrimary: isPrimary,
      );
    });
  }

  /// Transaction-aware primitive behind [addSpouseRelationship].
  ///
  /// Same contract as [addParentChildRelationshipInTransaction]: joins the
  /// caller's transaction instead of starting its own.
  Future<void> addSpouseRelationshipInTransaction({
    required String treeId,
    required String personAId,
    required String personBId,
    bool isPrimary = false,
  }) async {
    if (personAId == personBId) {
      throw ArgumentError('A person cannot be their own spouse.');
    }

    final a = await _personDao.getPersonById(personAId);
    final b = await _personDao.getPersonById(personBId);
    if (a == null || a.isDeleted || b == null || b.isDeleted) {
      throw ArgumentError(
        'Both people must exist to create a spouse relationship.',
      );
    }
    if (a.treeId != treeId || b.treeId != treeId) {
      throw ArgumentError('Both people must belong to tree $treeId.');
    }

    if (await _familyForPair(personAId, personBId) != null) {
      return; // already partners
    }

    final slots = canonicalPartnerSlots(
      firstId: a.id,
      firstGender: a.gender,
      secondId: b.id,
      secondGender: b.gender,
    );

    final now = DateTime.now();
    await _personDao.createFamily(
      FamiliesV2Companion.insert(
        id: IdGenerator.newId(),
        treeId: treeId,
        husbandId: Value(slots.husbandId),
        wifeId: Value(slots.wifeId),
        isPrimaryMarriage: Value(isPrimary),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  // The partner-slot rule lives in `lib/data/models/relationship_edges.dart`
  // (`canonicalPartnerSlots`), so this repository and the migration share one
  // definition instead of two copies that can drift apart.

  /// Ends a partnership. Idempotent: returns 1 when a partnership was ended,
  /// 0 when the two people are not partners.
  ///
  /// The partnership and the child relationships of the same family share one
  /// row, so children have to be accounted for:
  ///  * [removeChildRelationships] false (default) — refuse while the couple
  ///    still has child relationships, so parentage is never deleted by
  ///    accident;
  ///  * true — remove those child relationships first, then the partnership.
  ///
  /// The people themselves are never touched.
  Future<int> removeSpouseRelationship({
    required String treeId,
    required String personAId,
    required String personBId,
    bool removeChildRelationships = false,
  }) async {
    if (personAId == personBId) {
      throw ArgumentError(
        'A person has no spouse relationship with themselves.',
      );
    }

    return _database.transaction(() async {
      final family = await _familyForPair(personAId, personBId);
      if (family == null) return 0;

      final children = await _personDao.getChildrenForFamily(family.id);
      if (children.isNotEmpty && !removeChildRelationships) {
        throw StateError(
          'This partnership still records ${children.length} child '
          'relationship(s). Pass removeChildRelationships: true to remove '
          'those as well.',
        );
      }
      return _dissolveFamily(
        family.id,
        removeChildLinks: removeChildRelationships,
      );
    });
  }

  /// Removes [parentId] as a parent of [childId]. Idempotent: returns the number
  /// of links removed (0 when they are not related).
  ///
  /// A child is linked to a *family*, so when the parent has a partner in that
  /// family the removal would drop the partner's parentage too. That is refused
  /// unless [removeCoParent] is true, which acknowledges it explicitly.
  ///
  /// Neither the child, the parent nor the family is deleted.
  Future<int> removeParentChildRelationship({
    required String treeId,
    required String parentId,
    required String childId,
    bool removeCoParent = false,
  }) {
    return _database.transaction(() async {
      return removeParentChildRelationshipInTransaction(
        treeId: treeId,
        parentId: parentId,
        childId: childId,
        removeCoParent: removeCoParent,
      );
    });
  }

  /// Transaction-aware primitive behind [removeParentChildRelationship].
  ///
  /// Same contract: joins the caller's transaction instead of starting its
  /// own, so composite operations (see [removeSiblingRelationship]) can remove
  /// several links atomically.
  Future<int> removeParentChildRelationshipInTransaction({
    required String treeId,
    required String parentId,
    required String childId,
    bool removeCoParent = false,
  }) async {
    if (parentId == childId) {
      throw ArgumentError(
        'A person has no parent relationship with themselves.',
      );
    }

    final families = await _personDao.getFamiliesForPerson(parentId);
    final matched = <({FamiliesV2Data family, FamilyChildrenV2Data link})>[];
    for (final family in families) {
      final link = await _personDao.getFamilyChildLink(family.id, childId);
      if (link != null && !link.isDeleted) {
        matched.add((family: family, link: link));
      }
    }
    if (matched.isEmpty) return 0;

    final now = DateTime.now();
    var removed = 0;
    for (final entry in matched) {
      final coParentId = entry.family.husbandId == parentId
          ? entry.family.wifeId
          : entry.family.husbandId;
      if (coParentId != null && !removeCoParent) {
        throw StateError(
          '$childId is recorded as a child of $parentId and $coParentId in '
          'the same family, so removing this relationship would also drop '
          '$coParentId as a parent. Pass removeCoParent: true to do that, or '
          'end the partnership instead.',
        );
      }
      removed += await _personDao.markFamilyChildDeleted(entry.link.id, now);
    }
    return removed;
  }

  /// Unlinks [siblingId] as a sibling of [personId]. Returns the number of
  /// shared child links removed (0 when they share none).
  ///
  /// Siblinghood is derived, not stored: two people are siblings exactly when
  /// a family has both as children. Unlinking therefore means soft-deleting
  /// [siblingId]'s child links in the families they share with [personId] —
  /// which removes their parentage through those families. Any parentage
  /// [siblingId] has outside the shared families (a half-sibling's other
  /// parent) is untouched, and neither person is deleted.
  Future<int> removeSiblingRelationship({
    required String treeId,
    required String personId,
    required String siblingId,
  }) {
    if (personId == siblingId) {
      throw ArgumentError('A person cannot be their own sibling.');
    }

    return _database.transaction(() async {
      final myLinks =
          await (_database.select(_database.familyChildrenV2)..where(
                (t) => t.childId.equals(personId) & t.isDeleted.equals(false),
              ))
              .get();

      final now = DateTime.now();
      var removed = 0;
      for (final myLink in myLinks) {
        final family = await _personDao.getFamilyById(myLink.familyId);
        if (family == null || family.isDeleted || family.treeId != treeId) {
          continue;
        }
        final siblingLink = await _personDao.getFamilyChildLink(
          family.id,
          siblingId,
        );
        if (siblingLink == null || siblingLink.isDeleted) continue;
        removed += await _personDao.markFamilyChildDeleted(siblingLink.id, now);
      }
      return removed;
    });
  }

  /// Live partnerships of [personId], as rows rather than projections.
  Future<List<FamiliesV2Data>> getFamiliesForPerson(String personId) {
    return _personDao.getFamiliesForPerson(personId);
  }

  /// The live partnership family of the pair, or null when they are not
  /// partners.
  Future<FamiliesV2Data?> _familyForPair(
    String personAId,
    String personBId,
  ) async {
    for (final family in await _personDao.getFamiliesForPerson(personAId)) {
      if (family.husbandId == personBId || family.wifeId == personBId) {
        return family;
      }
    }
    return null;
  }

  /// Soft-deletes a partnership family. Private: callers use
  /// [removeSpouseRelationship], which resolves the family from the people.
  Future<int> _dissolveFamily(
    String familyId, {
    required bool removeChildLinks,
  }) async {
    final family = await _personDao.getFamilyById(familyId);
    if (family == null) return 0;
    if (family.isDeleted) return 0;

    final now = DateTime.now();
    final links = await _personDao.getChildrenForFamily(familyId);
    if (links.isNotEmpty) {
      if (!removeChildLinks) {
        throw StateError(
          'Family $familyId still has ${links.length} child link(s).',
        );
      }
      for (final link in links) {
        await _personDao.markFamilyChildDeleted(link.id, now);
      }
    }
    return _personDao.markFamilyDeleted(familyId, now);
  }

  Future<String> _createSingleParentFamily(
    String treeId,
    GenealogyPerson parent,
  ) async {
    final id = IdGenerator.newId();
    final now = DateTime.now();
    final isFemale = _isFemale(parent.gender);
    await _personDao.createFamily(
      FamiliesV2Companion.insert(
        id: id,
        treeId: treeId,
        husbandId: Value(isFemale ? null : parent.id),
        wifeId: Value(isFemale ? parent.id : null),
        isPrimaryMarriage: const Value(false),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return id;
  }

  static bool _isFemale(String gender) {
    final g = gender.trim().toUpperCase();
    return g == 'F' || g == 'FEMALE';
  }

  /// Loads one tree's structure and death/burial evidence before privacy filtering.
  ///
  /// The tree and fan-chart views traverse the family graph repeatedly; asking
  /// the database for parents/spouses/children once per node turns a single
  /// rebuild into hundreds of queries. This returns the graph those views walk.
  Future<FamilyGraph> loadFamilyGraph(
    String treeId, {
    TreeVisibilityScope scope = TreeVisibilityScope.owner,
    DateTime? now,
  }) async {
    final people = await (_database.select(
      _database.genealogyPersons,
    )..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false))).get();
    final families = await (_database.select(
      _database.familiesV2,
    )..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false))).get();

    final familyIds = families.map((family) => family.id).toList();
    final childLinks = familyIds.isEmpty
        ? const <FamilyChildrenV2Data>[]
        : await (_database.select(_database.familyChildrenV2)..where(
                (t) => t.familyId.isIn(familyIds) & t.isDeleted.equals(false),
              ))
              .get();

    final events = people.isEmpty
        ? <Event>[]
        : await (_database.select(
            _database.events,
          )..where((t) => t.personId.isIn(people.map((p) => p.id)))).get();
    return FamilyGraph.build(
      people: {for (final person in people) person.id: person},
      families: families,
      childLinks: childLinks,
      events: events,
      scope: scope,
      now: now,
    );
  }

  /// Ticks whenever the families of [personId] change. Typed as the rows it
  /// actually carries, not as `void`.
  Stream<List<FamiliesV2Data>> watchRelationshipsForPerson(String personId) {
    return _personDao.watchFamiliesForPerson(personId);
  }

  /// Streams the partnership rows of [treeId] (one per `families_v2` row).
  ///
  /// Only partnerships of live people are exposed: a family whose partners are
  /// all deleted belongs to nobody left in the tree.
  Stream<List<Partnership>> watchPartnerships(String treeId) {
    final familiesQuery = (_database.select(_database.familiesV2)
      ..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false)));
    final peopleQuery = (_database.select(_database.genealogyPersons)
      ..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false)));

    return Rx.combineLatest2<
      List<FamiliesV2Data>,
      List<GenealogyPerson>,
      List<Partnership>
    >(
      familiesQuery.watch(),
      peopleQuery.watch(),
      (families, people) =>
          _toPartnerships(families, {for (final p in people) p.id}),
    );
  }

  /// Streams the parent→child edges of [treeId].
  ///
  /// One edge per recorded parent, so a child with two parents yields two edges
  /// that share a [ParentChildRelationship.linkId]. Edges touching a deleted
  /// person are omitted.
  Stream<List<ParentChildRelationship>> watchParentChildRelationships(
    String treeId,
  ) {
    final familiesQuery = (_database.select(_database.familiesV2)
      ..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false)));
    // Only this tree's links are read: the previous version watched the whole
    // child-link table and filtered in Dart, so any change anywhere rebuilt the
    // tree from a full table scan.
    final linksQuery =
        (_database.select(_database.familyChildrenV2).join([
              innerJoin(
                _database.familiesV2,
                _database.familiesV2.id.equalsExp(
                  _database.familyChildrenV2.familyId,
                ),
              ),
            ])..where(
              _database.familiesV2.treeId.equals(treeId) &
                  _database.familyChildrenV2.isDeleted.equals(false),
            ))
            .map((row) => row.readTable(_database.familyChildrenV2));
    final peopleQuery = (_database.select(_database.genealogyPersons)
      ..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false)));

    return Rx.combineLatest3<
      List<FamiliesV2Data>,
      List<FamilyChildrenV2Data>,
      List<GenealogyPerson>,
      List<ParentChildRelationship>
    >(
      familiesQuery.watch(),
      linksQuery.watch(),
      peopleQuery.watch(),
      (families, links, people) => _toParentChildRelationships(
        (families: families, links: links),
        {for (final person in people) person.id},
      ),
    );
  }

  Future<List<Partnership>> getPartnerships(String treeId) async {
    final families = await (_database.select(
      _database.familiesV2,
    )..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false))).get();
    if (families.isEmpty) return const [];
    return _toPartnerships(families, await _livePersonIdsInTree(treeId));
  }

  Future<List<ParentChildRelationship>> getParentChildRelationships(
    String treeId,
  ) async {
    final families = await (_database.select(
      _database.familiesV2,
    )..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false))).get();
    if (families.isEmpty) return const [];

    final links =
        await (_database.select(_database.familyChildrenV2)..where(
              (t) =>
                  t.familyId.isIn(families.map((f) => f.id).toList()) &
                  t.isDeleted.equals(false),
            ))
            .get();
    return _toParentChildRelationships((
      families: families,
      links: links,
    ), await _livePersonIdsInTree(treeId));
  }

  Future<Set<String>> _livePersonIdsInTree(String treeId) async {
    final people = await (_database.select(
      _database.genealogyPersons,
    )..where((t) => t.treeId.equals(treeId) & t.isDeleted.equals(false))).get();
    return {for (final person in people) person.id};
  }

  static List<Partnership> _toPartnerships(
    List<FamiliesV2Data> families,
    Set<String> livePersonIds,
  ) {
    final partnerships = <Partnership>[];
    for (final family in families) {
      final husbandId = family.husbandId;
      final wifeId = family.wifeId;
      final liveHusband = husbandId != null && livePersonIds.contains(husbandId)
          ? husbandId
          : null;
      final liveWife = wifeId != null && livePersonIds.contains(wifeId)
          ? wifeId
          : null;
      // A family with no live partner belongs to nobody left in the tree.
      if (liveHusband == null && liveWife == null) continue;

      partnerships.add(
        Partnership(
          familyId: family.id,
          treeId: family.treeId,
          husbandId: liveHusband,
          wifeId: liveWife,
          marriageDate: family.marriageDate,
          isPrimary: family.isPrimaryMarriage,
        ),
      );
    }
    return partnerships;
  }

  /// Expands child links into one edge per recorded parent, skipping anyone who
  /// is no longer in the tree.
  static List<ParentChildRelationship> _toParentChildRelationships(
    ({List<FamiliesV2Data> families, List<FamilyChildrenV2Data> links})
    snapshot,
    Set<String> livePersonIds,
  ) {
    final parentIdsByFamily = <String, List<String>>{};
    for (final family in snapshot.families) {
      parentIdsByFamily[family.id] = [
        if (family.husbandId != null) family.husbandId!,
        if (family.wifeId != null) family.wifeId!,
      ].where(livePersonIds.contains).toList();
    }

    final edges = <ParentChildRelationship>[];
    for (final link in snapshot.links) {
      final parentIds = parentIdsByFamily[link.familyId];
      if (parentIds == null) continue; // family belongs to another tree
      if (!livePersonIds.contains(link.childId)) continue;
      for (final parentId in parentIds) {
        edges.add(
          ParentChildRelationship(
            linkId: link.id,
            familyId: link.familyId,
            parentId: parentId,
            childId: link.childId,
            relationshipType: link.relationshipType,
            birthOrder: link.birthOrder,
          ),
        );
      }
    }
    return edges;
  }

  Future<List<GenealogyPerson>> getParents(String childId) {
    return _relationshipDao.getParentPersonsOfChild(childId);
  }

  Future<List<GenealogyPerson>> getChildren(String parentId) {
    return _relationshipDao.getChildPersonsOfParent(parentId);
  }

  Future<List<GenealogyPerson>> getSpouses(String personId) {
    return _relationshipDao.getSpousePersonsOf(personId);
  }

  Future<List<GenealogyPerson>> getSiblings(String personId) {
    return _relationshipDao.getSiblingPersonsOf(personId);
  }

  Future<List<PersonRelationItem>> getParentItems(String childId) async {
    final items = await _relationshipDao.getParentPersonItemsOfChild(childId);
    return items
        .map(
          (item) => PersonRelationItem(
            person: item.person,
            groupType: PersonRelationGroupType.parents,
            relationshipId: item.relationshipId,
            relationshipType: item.relationshipType,
          ),
        )
        .toList();
  }

  Future<List<PersonRelationItem>> getChildItems(String parentId) async {
    final items = await _relationshipDao.getChildPersonItemsOfParent(parentId);
    return items
        .map(
          (item) => PersonRelationItem(
            person: item.person,
            groupType: PersonRelationGroupType.children,
            relationshipId: item.relationshipId,
            relationshipType: item.relationshipType,
          ),
        )
        .toList();
  }

  Future<List<PersonRelationItem>> getSpouseItems(String personId) async {
    final items = await _relationshipDao.getSpousePersonItemsOf(personId);
    return items
        .map(
          (item) => PersonRelationItem(
            person: item.person,
            groupType: PersonRelationGroupType.spouses,
            relationshipId: item.relationshipId,
          ),
        )
        .toList();
  }

  Future<List<PersonRelationItem>> getSiblingItems(String personId) async {
    final siblings = await _relationshipDao.getSiblingPersonsOf(personId);
    return siblings
        .map(
          (person) => PersonRelationItem(
            person: person,
            groupType: PersonRelationGroupType.siblings,
            relationshipId: '',
          ),
        )
        .toList();
  }

  // ---------------------------------------------------------------------------
  // Person bonds — the genogram's relationship dynamics.
  // ---------------------------------------------------------------------------

  /// The bond types the genogram renders. Closing the set here keeps the
  /// painter, the editor and the storage honest about what a `bond_type` can
  /// be.
  static const Set<String> personBondTypes = {
    'close',
    'conflict',
    'estranged',
    'distant',
  };

  /// Records [bondType] between two people. Idempotent: re-adding an
  /// existing pair's bond updates its type instead of failing.
  ///
  /// The pair is stored canonically ordered, so the stored row does not
  /// depend on argument order. Both people must exist, be live and belong to
  /// [treeId]; a person cannot have a bond with themselves.
  Future<void> addPersonBond({
    required String treeId,
    required String personAId,
    required String personBId,
    required String bondType,
    String? notes,
  }) async {
    if (personAId == personBId) {
      throw ArgumentError('A person cannot have a bond with themselves.');
    }
    if (!personBondTypes.contains(bondType)) {
      throw ArgumentError(
        'Unknown bond type: $bondType. Expected one of '
        '${personBondTypes.toList()..sort()}.',
      );
    }

    await _database.transaction(() async {
      final a = await _personDao.getPersonById(personAId);
      final b = await _personDao.getPersonById(personBId);
      if (a == null || a.isDeleted || b == null || b.isDeleted) {
        throw ArgumentError('Both people must exist to record a bond.');
      }
      if (a.treeId != treeId || b.treeId != treeId) {
        throw ArgumentError('Both people must belong to tree $treeId.');
      }

      final first = personAId.compareTo(personBId) <= 0 ? personAId : personBId;
      final second = identical(first, personAId) ? personBId : personAId;
      final now = DateTime.now();

      final existing =
          await (_database.select(_database.personBonds)..where(
                (t) => t.personAId.equals(first) & t.personBId.equals(second),
              ))
              .getSingleOrNull();

      if (existing != null) {
        await (_database.update(
          _database.personBonds,
        )..where((t) => t.id.equals(existing.id))).write(
          PersonBondsCompanion(
            bondType: Value(bondType),
            notes: Value(notes?.trim()),
            treeId: Value(treeId),
            updatedAt: Value(now),
          ),
        );
        return;
      }

      await _personDao.createPersonBond(
        PersonBondsCompanion.insert(
          id: IdGenerator.newId(),
          personAId: first,
          personBId: second,
          bondType: bondType,
          notes: Value(notes?.trim()),
          treeId: treeId,
          createdAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    });
  }

  /// Removes the bond between two people, whichever order they are given.
  /// Returns 1 when a bond was removed, 0 when there was none.
  Future<int> removePersonBond({
    required String personAId,
    required String personBId,
  }) {
    final first = personAId.compareTo(personBId) <= 0 ? personAId : personBId;
    final second = identical(first, personAId) ? personBId : personAId;
    return (_database.delete(
          _database.personBonds,
        )..where((t) => t.personAId.equals(first) & t.personBId.equals(second)))
        .go();
  }

  /// Every bond recorded in [treeId], for the genogram to draw.
  Future<List<PersonBond>> getBondsForTree(String treeId) {
    return (_database.select(
      _database.personBonds,
    )..where((t) => t.treeId.equals(treeId))).get();
  }
}
