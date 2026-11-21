import '../database/app_database.dart';

/// Conservative domain inference. With [now] supplied this is deterministic.
/// The schema's explicit deceased flag is stored as `isLiving == false`.
bool inferIsLiving(
  GenealogyPerson person, {
  DateTime? now,
  int maxHumanLifespanYears = 110,
}) => inferLivingFromFacts(
  birthDate: person.birthDate,
  birthDateQualifier: person.birthDateQualifier,
  deathDate: person.deathDate,
  deathDateQualifier: person.deathDateQualifier,
  hasDeathFact: person.deathPlace?.trim().isNotEmpty ?? false,
  isDeceased: !person.isLiving,
  now: now,
  maxHumanLifespanYears: maxHumanLifespanYears,
);

/// Scalar entry point for legacy date-only formatters. Event evidence is folded
/// into the explicit deceased flag by the graph loader, before redaction.
bool inferLivingFromFacts({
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
    return false;
  }
  final birthYear = birthDate?.year ?? extractLifespanYear(birthDateQualifier);
  if (birthYear != null &&
      (now ?? DateTime.now()).year - birthYear > maxHumanLifespanYears) {
    return false;
  }
  return true;
}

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
