import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'person_lifespan_policy.dart';
import 'person_projection.dart';
import 'projected_person_record.dart';
import 'tree_visibility_scope.dart';

export 'tree_visibility_scope.dart';

/// An in-memory view of one tree's family structure.
///
/// Built from three queries — the tree's people, its partnerships and their child
/// links — so a caller can walk the family structure as often as it likes without
/// a database round trip per node. The tree and fan-chart views used to ask for
/// parents/spouses/children once per person, which cost several queries per node
/// on every rebuild.
///
/// Only live rows are included: this is the view the UI renders, so deleted
/// people, dissolved families and removed child links are absent by construction.
class FamilyGraph {
  factory FamilyGraph({
    required Map<String, GenealogyPerson> people,
    required List<FamiliesV2Data> families,
    required List<FamilyChildrenV2Data> childLinks,
    TreeVisibilityScope scope = TreeVisibilityScope.owner,
    DateTime? now,
    Iterable<Event> events = const [],
  }) => FamilyGraph.build(
    people: people,
    families: families,
    childLinks: childLinks,
    scope: scope,
    now: now,
    events: events,
  );

  /// All public construction paths enforce the same absent-by-construction
  /// boundary. No original person/family row is retained behind redacted data.
  factory FamilyGraph.build({
    required Map<String, GenealogyPerson> people,
    required List<FamiliesV2Data> families,
    required List<FamilyChildrenV2Data> childLinks,
    TreeVisibilityScope scope = TreeVisibilityScope.owner,
    DateTime? now,
    Iterable<Event> events = const [],
  }) {
    final reference = now ?? DateTime.now();
    final eventsByPerson = <String, List<Event>>{};
    for (final event in events) {
      eventsByPerson.putIfAbsent(event.personId, () => []).add(event);
    }
    final visible = <String, GenealogyPerson>{};
    final redacted = <String>{};
    for (final original in people.values) {
      if (original.isDeleted) continue;
      if (!scope.includesPrivate &&
          (original.isPrivate || original.privacyLevel > 0)) {
        continue;
      }
      final person = original;
      final assessment = assessLifespan(
        original,
        now: reference,
        events: eventsByPerson[original.id] ?? const [],
      );
      final living = assessment.isLiving;
      if (living && scope == TreeVisibilityScope.publicLink) continue;
      final normalized = person.copyWith(isLiving: living);
      if ((living && scope.redactsLiving) ||
          (original is ProjectedPersonRecord && original.isRedacted)) {
        redacted.add(person.id);
        // Allow-list projection: newly added database fields cannot silently
        // become visible to a shared viewer. Media is non-public by default.
        visible[person.id] = GenealogyPerson(
          id: person.id,
          firstName: person.firstName,
          middleName: person.middleName,
          lastName: person.lastName,
          gender: person.gender,
          displayNameFormat: 'birth_married',
          isLiving: true,
          isPrivate: false,
          privacyLevel: 0,
          treeId: person.treeId,
          uuid: '',
          isDeleted: false,
          createdAt: DateTime.utc(1970),
          updatedAt: DateTime.utc(1970),
        );
      } else {
        visible[person.id] = normalized;
      }
      visible[person.id] = ProjectedPersonRecord(
        visible[person.id]!,
        scope: scope,
        isRedacted: redacted.contains(person.id),
        assessment: assessment,
      );
    }
    final safeFamilies = <FamiliesV2Data>[];
    for (final family in families) {
      if (family.isDeleted) continue;
      final husband = visible.containsKey(family.husbandId)
          ? family.husbandId
          : null;
      final wife = visible.containsKey(family.wifeId) ? family.wifeId : null;
      if (husband == null && wife == null) continue;
      final sensitive =
          !scope.includesPrivate &&
          (husband != family.husbandId ||
              wife != family.wifeId ||
              redacted.contains(husband) ||
              redacted.contains(wife) ||
              childLinks.any(
                (link) =>
                    link.familyId == family.id &&
                    (!visible.containsKey(link.childId) ||
                        redacted.contains(link.childId)),
              ));
      // Family notes, names and marriage details can identify omitted people.
      safeFamilies.add(
        sensitive
            ? FamiliesV2Data(
                id: family.id,
                treeId: family.treeId,
                husbandId: husband,
                wifeId: wife,
                wifeTookHusbandName: false,
                husbandTookWifeName: false,
                hyphenatedSurname: false,
                noNameChange: false,
                wifeRevertedToMaiden: false,
                husbandRevertedName: false,
                relationshipType: family.relationshipType,
                isPrimaryMarriage: family.isPrimaryMarriage,
                isDeleted: false,
                createdAt: DateTime.utc(1970),
                updatedAt: DateTime.utc(1970),
              )
            : family.copyWith(
                husbandId: Value(husband),
                wifeId: Value(wife),
                privateNotes: scope.includesPrivate
                    ? Value(family.privateNotes)
                    : const Value(null),
              ),
      );
    }
    final familyIds = {for (final family in safeFamilies) family.id};
    return FamilyGraph._(
      people: visible,
      families: safeFamilies,
      childLinks: [
        for (final link in childLinks)
          if (!link.isDeleted &&
              visible.containsKey(link.childId) &&
              familyIds.contains(link.familyId))
            link,
      ],
      scope: scope,
      redactedPersonIds: redacted,
    );
  }

  FamilyGraph._({
    required Map<String, GenealogyPerson> people,
    required List<FamiliesV2Data> families,
    required List<FamilyChildrenV2Data> childLinks,
    required this.scope,
    required Set<String> redactedPersonIds,
  }) : redactedPersonIds = Set.unmodifiable(redactedPersonIds),
       people = Map.unmodifiable(people),
       _familiesById = {for (final family in families) family.id: family},
       _familiesByPartner = _indexFamiliesByPartner(families),
       _linksByFamily = _indexLinksByFamily(childLinks),
       _linksByChild = _indexLinksByChild(childLinks);

  /// Every person in the tree, by id.
  final Map<String, GenealogyPerson> people;

  final TreeVisibilityScope scope;
  final Set<String> redactedPersonIds;
  bool isRedacted(String personId) => redactedPersonIds.contains(personId);

  PersonProjection? node(String id) {
    final value = person(id);
    return value == null
        ? null
        : PersonProjection(
            person: value,
            isRedacted: isRedacted(id),
            scope: scope,
            lifespan: assessLifespan(value),
          );
  }

  /// Applying a stricter policy never reloads or resurrects removed data.
  FamilyGraph forScope(TreeVisibilityScope scope, {DateTime? now}) {
    // A read-only graph cannot mint editor privileges by re-scoping.
    if (this.scope != TreeVisibilityScope.owner &&
        this.scope != TreeVisibilityScope.collaborator &&
        (scope == TreeVisibilityScope.owner ||
            scope == TreeVisibilityScope.collaborator)) {
      scope = this.scope;
    }
    final graph = FamilyGraph.build(
      people: people,
      families: _familiesById.values.toList(),
      childLinks: _linksByFamily.values.expand((links) => links).toList(),
      scope: scope,
      now: now,
    );
    return FamilyGraph._(
      people: graph.people,
      families: graph._familiesById.values.toList(),
      childLinks: graph._linksByFamily.values.expand((links) => links).toList(),
      scope: scope,
      redactedPersonIds: {
        ...graph.redactedPersonIds,
        ...redactedPersonIds.where(graph.contains),
      },
    );
  }

  final Map<String, FamiliesV2Data> _familiesById;
  final Map<String, List<FamiliesV2Data>> _familiesByPartner;
  final Map<String, List<FamilyChildrenV2Data>> _linksByFamily;
  final Map<String, List<FamilyChildrenV2Data>> _linksByChild;

  int get personCount => people.length;

  GenealogyPerson? person(String id) => people[id];

  bool contains(String id) => people.containsKey(id);

  /// The family row for [familyId], or null. Exporters and callers that need
  /// the raw partnership fields (marriage date, place) beyond the grouping
  /// use this.
  FamiliesV2Data? familyById(String familyId) => _familiesById[familyId];

  /// All privacy-projected unions, including a single partner without children.
  /// Unlike chart groupings this does not omit non-renderable unions.
  Iterable<FamiliesV2Data> get visibleFamilies => _familiesById.values;

  /// The recorded parents of [personId], resolved to people.
  List<GenealogyPerson> parentsOf(String personId) {
    final result = <String, GenealogyPerson>{};
    for (final link in _linksByChild[personId] ?? const []) {
      for (final partnerId in partnerIdsOf(link.familyId)) {
        final parent = people[partnerId];
        if (parent != null) result[partnerId] = parent;
      }
    }
    return result.values.toList();
  }

  /// How [childId] is linked into [familyId] (`biological`, `adopted`,
  /// `foster`, `step`), or null when there is no such live link. The genogram
  /// view uses it to dash non-biological parentage lines.
  String? childLinkType(String familyId, String childId) {
    for (final link
        in _linksByFamily[familyId] ?? const <FamilyChildrenV2Data>[]) {
      if (link.childId == childId) return link.relationshipType;
    }
    return null;
  }

  /// The recorded children of [personId], resolved to people.
  List<GenealogyPerson> childrenOf(String personId) {
    final result = <String, GenealogyPerson>{};
    for (final family in _familiesByPartner[personId] ?? const []) {
      for (final link in _linksByFamily[family.id] ?? const []) {
        final child = people[link.childId];
        if (child != null) result[child.id] = child;
      }
    }
    return result.values.toList();
  }

  /// The recorded partners of [personId], resolved to people.
  List<GenealogyPerson> spousesOf(String personId) {
    final result = <String, GenealogyPerson>{};
    for (final family in _familiesByPartner[personId] ?? const []) {
      for (final partnerId in partnerIdsOf(family.id)) {
        if (partnerId == personId) continue;
        final partner = people[partnerId];
        if (partner != null) result[partnerId] = partner;
      }
    }
    return result.values.toList();
  }

  /// The couples that involve at least one of [personIds], trimmed to the
  /// partners and children that are also in [personIds].
  ///
  /// Tree layouts need the family grouping itself ("these two partners and
  /// these children form one union"), not just pairwise parent/child lookups:
  /// spouses have to share a row, which no per-person relationship query can
  /// express. Children are ordered by birth order where recorded.
  List<FamilyGrouping> familiesAmong(Set<String> personIds) {
    final groupings = <FamilyGrouping>[];
    for (final family in _familiesById.values) {
      final partners = partnerIdsOf(
        family.id,
      ).where(personIds.contains).toList(growable: false);
      if (partners.isEmpty) continue;

      final links = [...?_linksByFamily[family.id]]
        ..sort((a, b) {
          final left = a.birthOrder;
          final right = b.birthOrder;
          if (left == null && right == null) return 0;
          if (left == null) return 1;
          if (right == null) return -1;
          return left.compareTo(right);
        });
      final children = [
        for (final link in links)
          if (personIds.contains(link.childId)) link.childId,
      ];

      // A lone partner with no visible children adds nothing; a couple without
      // children still needs to be grouped so the two cards sit side by side.
      if (partners.length < 2 && children.isEmpty) continue;

      groupings.add(
        FamilyGrouping(
          familyId: family.id,
          partnerIds: partners,
          childIds: children,
        ),
      );
    }
    return groupings;
  }

  /// The recorded partners of a family, in slot order.
  List<String> partnerIdsOf(String familyId) {
    final family = _familiesById[familyId];
    if (family == null) return const [];
    return [
      if (family.husbandId != null) family.husbandId!,
      if (family.wifeId != null) family.wifeId!,
    ];
  }

  static Map<String, List<FamiliesV2Data>> _indexFamiliesByPartner(
    List<FamiliesV2Data> families,
  ) {
    final index = <String, List<FamiliesV2Data>>{};
    for (final family in families) {
      for (final partnerId in [family.husbandId, family.wifeId]) {
        if (partnerId == null) continue;
        index.putIfAbsent(partnerId, () => []).add(family);
      }
    }
    return index;
  }

  static Map<String, List<FamilyChildrenV2Data>> _indexLinksByFamily(
    List<FamilyChildrenV2Data> links,
  ) {
    final index = <String, List<FamilyChildrenV2Data>>{};
    for (final link in links) {
      index.putIfAbsent(link.familyId, () => []).add(link);
    }
    return index;
  }

  static Map<String, List<FamilyChildrenV2Data>> _indexLinksByChild(
    List<FamilyChildrenV2Data> links,
  ) {
    final index = <String, List<FamilyChildrenV2Data>>{};
    for (final link in links) {
      index.putIfAbsent(link.childId, () => []).add(link);
    }
    return index;
  }
}

/// One couple (a `families_v2` row) reduced to the people the caller cares
/// about: the partners and children of that union that are in the visible set.
class FamilyGrouping {
  const FamilyGrouping({
    required this.familyId,
    required this.partnerIds,
    required this.childIds,
  });

  final String familyId;

  /// One or two partners, in husband/wife slot order.
  final List<String> partnerIds;

  /// Children of this union, oldest first where birth order is recorded.
  final List<String> childIds;
}

/// Compatibility name for existing graph node consumers.
typedef FamilyGraphNode = PersonProjection;
