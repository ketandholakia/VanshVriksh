import '../../data/database/app_database.dart';
import '../../data/models/relationship_edges.dart';
import 'genealogy_date.dart';

class ChronologyWarning {
  const ChronologyWarning(
    this.code,
    this.personId,
    this.message, {
    this.relatedPersonId,
    this.familyId,
  });
  final String code;
  final String personId;
  final String message;
  final String? relatedPersonId;
  final String? familyId;
}

/// Non-blocking: only disjoint possible intervals produce a warning.
/// ABT/EST/CAL use an explicit, conservative two-year uncertainty window.
List<ChronologyWarning> validateChronology({
  required Map<String, GenealogyPerson> people,
  required Iterable<ParentChildRelationship> parentage,
  required Iterable<FamiliesV2Data> families,
}) {
  final result = <ChronologyWarning>[];
  GenealogyDate birth(GenealogyPerson p) =>
      GenealogyDate.fromFields(p.birthDate, p.birthDateQualifier);
  GenealogyDate death(GenealogyPerson p) =>
      GenealogyDate.fromFields(p.deathDate, p.deathDateQualifier);
  bool before(GenealogyDate a, GenealogyDate b) =>
      a.latest != null && b.earliest != null && a.latest!.isBefore(b.earliest!);
  for (final p in people.values) {
    if (before(death(p), birth(p))) {
      result.add(
        ChronologyWarning(
          'deathBeforeBirth',
          p.id,
          '${p.firstName}: death precedes birth.',
        ),
      );
    }
  }
  for (final edge in parentage) {
    if (edge.relationshipType != 'biological') continue;
    final parent = people[edge.parentId];
    final child = people[edge.childId];
    if (parent == null || child == null) continue;
    final pb = birth(parent), cb = birth(child), pd = death(parent);
    String? code;
    if (before(cb, pb)) {
      code = 'childBeforeParentBirth';
    } else if (cb.latest != null &&
        pb.earliest != null &&
        cb.latest!.isBefore(
          DateTime.utc(
            pb.earliest!.year + 12,
            pb.earliest!.month,
            pb.earliest!.day,
          ),
        )) {
      code = 'parentUnder12';
    }
    if (code != null) {
      result.add(
        ChronologyWarning(
          code,
          child.id,
          '${child.firstName}: implausible birth relative to ${parent.firstName}.',
          relatedPersonId: parent.id,
        ),
      );
    }
    if (cb.earliest != null && pd.latest != null) {
      final female = isFemaleGender(parent.gender);
      final male = const {'m', 'male'}.contains(parent.gender.toLowerCase());
      final limit = female
          ? pd.latest!
          : DateTime.utc(pd.latest!.year, pd.latest!.month + 9, pd.latest!.day);
      if ((female || male) && cb.earliest!.isAfter(limit)) {
        result.add(
          ChronologyWarning(
            'childAfterParentDeath',
            child.id,
            '${child.firstName}: birth is after ${parent.firstName}\'s death${female ? '' : ' plus nine months'}.',
            relatedPersonId: parent.id,
          ),
        );
      }
    }
  }
  for (final family in families) {
    final marriage = GenealogyDate.fromFields(
      family.marriageDate,
      family.marriageDateQualifier,
    );
    for (final id in [family.husbandId, family.wifeId]) {
      final partner = people[id];
      if (partner != null && before(marriage, birth(partner))) {
        result.add(
          ChronologyWarning(
            'marriageBeforeBirth',
            partner.id,
            '${partner.firstName}: marriage precedes birth.',
            familyId: family.id,
          ),
        );
      }
    }
  }
  return result;
}
