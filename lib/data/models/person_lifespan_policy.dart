import '../database/app_database.dart';

enum LifespanReason {
  explicitDeath,
  deathEvent,
  burialOrCremationEvent,
  ageThreshold,
  potentiallyLiving,
}

final class LifespanAssessment {
  const LifespanAssessment(this.reason);
  final LifespanReason reason;
  bool get isLiving => reason == LifespanReason.potentiallyLiving;
  bool get hasRecordedDeathEvidence => switch (reason) {
    LifespanReason.explicitDeath ||
    LifespanReason.deathEvent ||
    LifespanReason.burialOrCremationEvent => true,
    _ => false,
  };
}

/// Projection metadata is never persisted as recorded evidence.
final _assessments = Expando<LifespanAssessment>('lifespan assessment');

void attachLifespanAssessment(
  GenealogyPerson person,
  LifespanAssessment value,
) {
  _assessments[person] = value;
}

LifespanAssessment assessLifespan(
  GenealogyPerson person, {
  Iterable<Event> events = const [],
  DateTime? now,
  int maxHumanLifespanYears = 110,
}) {
  final recorded = _assessments[person];
  final explicit =
      recorded?.reason == LifespanReason.explicitDeath ||
      (recorded == null && !person.isLiving) ||
      person.deathDate != null ||
      (person.deathDateQualifier?.trim().isNotEmpty ?? false) ||
      (person.deathPlace?.trim().isNotEmpty ?? false);
  if (explicit) return const LifespanAssessment(LifespanReason.explicitDeath);
  final types = events
      .where((e) => e.personId == person.id)
      .map((e) => e.eventType.trim().toLowerCase())
      .toSet();
  if (types.any(const {'death', 'deat'}.contains) ||
      recorded?.reason == LifespanReason.deathEvent) {
    return const LifespanAssessment(LifespanReason.deathEvent);
  }
  if (types.any(const {'burial', 'buri', 'cremation', 'crem'}.contains) ||
      recorded?.reason == LifespanReason.burialOrCremationEvent) {
    return const LifespanAssessment(LifespanReason.burialOrCremationEvent);
  }
  if (recorded != null && now == null) return recorded;
  return assessLivingFromFacts(
    birthDate: person.birthDate,
    birthDateQualifier: person.birthDateQualifier,
    now: now,
    maxHumanLifespanYears: maxHumanLifespanYears,
  );
}

/// Conservative domain inference. With [now] supplied this is deterministic.
/// The schema's explicit deceased flag is stored as `isLiving == false`.
bool inferIsLiving(
  GenealogyPerson person, {
  DateTime? now,
  int maxHumanLifespanYears = 110,
}) => assessLifespan(
  person,
  now: now,
  maxHumanLifespanYears: maxHumanLifespanYears,
).isLiving;

/// Scalar assessment for legacy date-only formatters. The graph separately
/// preserves event provenance rather than conflating it with explicit flags.
LifespanAssessment assessLivingFromFacts({
  DateTime? birthDate,
  String? birthDateQualifier,
  DateTime? deathDate,
  String? deathDateQualifier,
  bool isDeceased = false,
  bool hasDeathFact = false,
  DateTime? now,
  int maxHumanLifespanYears = 110,
}) {
  if (isDeceased ||
      hasDeathFact ||
      deathDate != null ||
      (deathDateQualifier?.trim().isNotEmpty ?? false)) {
    return const LifespanAssessment(LifespanReason.explicitDeath);
  }
  final birthYear = birthDate?.year ?? extractLifespanYear(birthDateQualifier);
  if (birthYear != null &&
      (now ?? DateTime.now()).year - birthYear > maxHumanLifespanYears) {
    return const LifespanAssessment(LifespanReason.ageThreshold);
  }
  return const LifespanAssessment(LifespanReason.potentiallyLiving);
}

bool inferLivingFromFacts({
  DateTime? birthDate,
  String? birthDateQualifier,
  DateTime? deathDate,
  String? deathDateQualifier,
  bool isDeceased = false,
  bool hasDeathFact = false,
  DateTime? now,
  int maxHumanLifespanYears = 110,
}) => assessLivingFromFacts(
  birthDate: birthDate,
  birthDateQualifier: birthDateQualifier,
  deathDate: deathDate,
  deathDateQualifier: deathDateQualifier,
  isDeceased: isDeceased,
  hasDeathFact: hasDeathFact,
  now: now,
  maxHumanLifespanYears: maxHumanLifespanYears,
).isLiving;

int? extractLifespanYear(String? text) {
  final match = RegExp(r'\b(\d{4})\b').firstMatch(text ?? '');
  return match == null ? null : int.tryParse(match.group(1)!);
}

bool isDeathOrBurialEvent(String type) => const {
  'death',
  'deat',
  'burial',
  'buri',
  'cremation',
  'crem',
}.contains(type.trim().toLowerCase());
