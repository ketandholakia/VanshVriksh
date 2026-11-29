import '../../core/extensions/genealogy_person_extensions.dart';
import '../database/app_database.dart';
import 'person_lifespan_policy.dart';

class DuplicateMergePreview {
  const DuplicateMergePreview({
    required this.eventCount,
    required this.noteCount,
    required this.mediaCount,
    required this.relationshipCount,
  });

  final int eventCount;
  final int noteCount;
  final int mediaCount;
  final int relationshipCount;
}

class DuplicateCandidate {
  const DuplicateCandidate({
    required this.primary,
    required this.duplicate,
    required this.score,
    required this.reason,
    required this.matchDetails,
    required this.preview,
    required this.isMarked,
  });

  final GenealogyPerson primary;
  final GenealogyPerson duplicate;
  final int score;
  final String reason;
  final List<String> matchDetails;
  final DuplicateMergePreview preview;
  final bool isMarked;
}

/// Normalized comparison keys for one person, computed once.
///
/// [normalizeDuplicateName] runs dozens of transliteration passes over the
/// name; recomputing them for every pair of a pairwise scan dominates the
/// scan's cost on large trees. Profiles hoist that work out of the loop, and
/// because they are plain immutable data over [GenealogyPerson] they are safe
/// to build and use on any isolate.
class DuplicateProfile {
  DuplicateProfile._({
    required this.person,
    required this.normalizedName,
    required this.structuredKey,
    required this.normalizedLastName,
    required this.birthYear,
    required this.deathYear,
    required this.completeness,
  });

  factory DuplicateProfile.of(GenealogyPerson person) {
    return DuplicateProfile._(
      person: person,
      normalizedName: normalizeDuplicateName(_displayName(person)),
      structuredKey: _structuredKey(person),
      normalizedLastName: _normalizedText(person.lastName),
      birthYear: person.birthDate?.year,
      deathYear: person.deathDate?.year,
      completeness: _completenessScore(person),
    );
  }

  final GenealogyPerson person;
  final String normalizedName;
  final String structuredKey;
  final String normalizedLastName;
  final int? birthYear;
  final int? deathYear;
  final int completeness;
}

/// Scores [a] against [b] for duplicate likelihood.
///
/// Returns null below the review threshold; otherwise the more complete
/// record of the two as `primary` and the other as `duplicate`. Shared parent
/// and partner name counts (from GEDCOM import context) raise the score.
DuplicateCandidate? scoreDuplicate(
  GenealogyPerson a,
  GenealogyPerson b, {
  int sharedParents = 0,
  int sharedPartners = 0,
}) {
  return scoreDuplicateProfiles(
    DuplicateProfile.of(a),
    DuplicateProfile.of(b),
    sharedParents: sharedParents,
    sharedPartners: sharedPartners,
  );
}

/// The pairwise scorer over precomputed [DuplicateProfile]s.
///
/// Behavior is identical to [scoreDuplicate]; callers that scan many pairs
/// should build profiles once and call this directly.
DuplicateCandidate? scoreDuplicateProfiles(
  DuplicateProfile a,
  DuplicateProfile b, {
  int sharedParents = 0,
  int sharedPartners = 0,
}) {
  final nameA = a.normalizedName;
  final nameB = b.normalizedName;
  final fullNameMatch = nameA.isNotEmpty && nameA == nameB;
  final nameDistance = _levenshtein(nameA, nameB);
  final nameSimilarity = _similarityFromDistance(nameA, nameB, nameDistance);
  final structuredA = a.structuredKey;
  final structuredB = b.structuredKey;
  final structuredMatch = structuredA == structuredB && structuredA.isNotEmpty;
  final structuredDistance = _levenshtein(structuredA, structuredB);
  final structuredSimilarity = _similarityFromDistance(
    structuredA,
    structuredB,
    structuredDistance,
  );

  final birthYearA = a.birthYear;
  final birthYearB = b.birthYear;
  final deathYearA = a.deathYear;
  final deathYearB = b.deathYear;

  final sameBirthYear =
      birthYearA != null && birthYearB != null && birthYearA == birthYearB;
  final closeBirthYear =
      birthYearA != null &&
      birthYearB != null &&
      (birthYearA - birthYearB).abs() <= 1;
  final sameDeathYear =
      deathYearA != null && deathYearB != null && deathYearA == deathYearB;
  final closeDeathYear =
      deathYearA != null &&
      deathYearB != null &&
      (deathYearA - deathYearB).abs() <= 1;
  final sameLastName =
      a.normalizedLastName == b.normalizedLastName &&
      a.normalizedLastName.isNotEmpty;

  final score =
      _duplicateScore(
        fullNameMatch: fullNameMatch,
        nameSimilarity: nameSimilarity,
        nameDistance: nameDistance,
        structuredMatch: structuredMatch,
        structuredSimilarity: structuredSimilarity,
        sameBirthYear: sameBirthYear,
        closeBirthYear: closeBirthYear,
        sameDeathYear: sameDeathYear,
        closeDeathYear: closeDeathYear,
        sameLastName: sameLastName,
      ) +
      sharedParents * 15 +
      sharedPartners * 10;

  if (score < 62) return null;

  final reason = _duplicateReason(
    fullNameMatch: fullNameMatch,
    nameSimilarity: nameSimilarity,
    structuredMatch: structuredMatch,
    structuredSimilarity: structuredSimilarity,
    sameBirthYear: sameBirthYear,
    closeBirthYear: closeBirthYear,
    sameDeathYear: sameDeathYear,
    closeDeathYear: closeDeathYear,
    sameLastName: sameLastName,
  );

  final firstIsPrimary = a.completeness >= b.completeness;
  final matchDetails = _matchDetails(
    fullNameMatch: fullNameMatch,
    nameSimilarity: nameSimilarity,
    structuredMatch: structuredMatch,
    structuredSimilarity: structuredSimilarity,
    sameBirthYear: sameBirthYear,
    closeBirthYear: closeBirthYear,
    sameDeathYear: sameDeathYear,
    closeDeathYear: closeDeathYear,
    sameLastName: sameLastName,
  );

  return DuplicateCandidate(
    primary: firstIsPrimary ? a.person : b.person,
    duplicate: firstIsPrimary ? b.person : a.person,
    score: score,
    reason: reason,
    matchDetails: matchDetails,
    preview: const DuplicateMergePreview(
      eventCount: 0,
      noteCount: 0,
      mediaCount: 0,
      relationshipCount: 0,
    ),
    isMarked: false,
  );
}

/// Scores every pair of [people] and returns the candidates above the
/// threshold, in list order.
///
/// Pure and isolate-safe: no database or Flutter state is touched, so the
/// whole scan can run off the UI isolate. When [anchorIds] is given, only
/// pairs where at least one person is an anchor are considered — the GEDCOM
/// importer uses this to compare imported records against everyone without
/// rescanning pre-existing pairs. The name-context maps supply the shared
/// parent/partner name counts that raise a pair's score.
List<DuplicateCandidate> findDuplicateCandidates(
  List<GenealogyPerson> people, {
  Set<String>? anchorIds,
  Map<String, Set<String>> parentNameContexts = const {},
  Map<String, Set<String>> partnerNameContexts = const {},
}) {
  final profiles = [for (final person in people) DuplicateProfile.of(person)];
  final results = <DuplicateCandidate>[];
  for (var i = 0; i < profiles.length; i++) {
    for (var j = i + 1; j < profiles.length; j++) {
      final first = profiles[i];
      final second = profiles[j];
      if (anchorIds != null &&
          !anchorIds.contains(first.person.id) &&
          !anchorIds.contains(second.person.id)) {
        continue;
      }
      final candidate = scoreDuplicateProfiles(
        first,
        second,
        sharedParents: sharedNameCount(
          parentNameContexts[first.person.id],
          parentNameContexts[second.person.id],
        ),
        sharedPartners: sharedNameCount(
          partnerNameContexts[first.person.id],
          partnerNameContexts[second.person.id],
        ),
      );
      if (candidate != null) results.add(candidate);
    }
  }
  return results;
}

/// How many non-empty names two name sets share. Missing (null) sets count
/// as no overlap, matching the pre-context behavior.
int sharedNameCount(Set<String>? first, Set<String>? second) {
  if (first == null || second == null) return 0;
  return first.intersection(second).where((name) => name.isNotEmpty).length;
}

/// Display name used for duplicate ordering.
String duplicateDisplayName(GenealogyPerson person) => _displayName(person);

int _duplicateScore({
  required bool fullNameMatch,
  required double nameSimilarity,
  required int nameDistance,
  required bool structuredMatch,
  required double structuredSimilarity,
  required bool sameBirthYear,
  required bool closeBirthYear,
  required bool sameDeathYear,
  required bool closeDeathYear,
  required bool sameLastName,
}) {
  var score = 0;

  if (fullNameMatch) score += 50;
  score += (nameSimilarity * 30).round();
  if (nameDistance <= 2) score += 10;
  if (structuredMatch) score += 35;
  score += (structuredSimilarity * 20).round();
  if (sameLastName) score += 15;
  if (sameBirthYear) score += 20;
  if (closeBirthYear) score += 8;
  if (sameDeathYear) score += 10;
  if (closeDeathYear) score += 4;

  return score;
}

String _duplicateReason({
  required bool fullNameMatch,
  required double nameSimilarity,
  required bool structuredMatch,
  required double structuredSimilarity,
  required bool sameBirthYear,
  required bool closeBirthYear,
  required bool sameDeathYear,
  required bool closeDeathYear,
  required bool sameLastName,
}) {
  final parts = <String>[];
  if (fullNameMatch) parts.add('same name');
  if (!fullNameMatch && nameSimilarity >= 0.75) {
    parts.add('similar name');
  }
  if (structuredMatch) parts.add('same structured name');
  if (!structuredMatch && structuredSimilarity >= 0.75) {
    parts.add('similar structured name');
  }
  if (sameBirthYear) parts.add('same birth year');
  if (!sameBirthYear && closeBirthYear) parts.add('near birth year');
  if (sameDeathYear) parts.add('same death year');
  if (!sameDeathYear && closeDeathYear) parts.add('near death year');
  if (sameLastName) parts.add('same last name');

  return parts.isEmpty ? 'possible duplicate' : parts.join(', ');
}

List<String> _matchDetails({
  required bool fullNameMatch,
  required double nameSimilarity,
  required bool structuredMatch,
  required double structuredSimilarity,
  required bool sameBirthYear,
  required bool closeBirthYear,
  required bool sameDeathYear,
  required bool closeDeathYear,
  required bool sameLastName,
}) {
  final details = <String>[];
  if (fullNameMatch) {
    details.add('exact name match');
  } else if (nameSimilarity >= 0.75) {
    details.add('fuzzy name match');
  }

  if (structuredMatch) {
    details.add('structured name match');
  } else if (structuredSimilarity >= 0.75) {
    details.add('structured name similarity');
  }

  if (sameBirthYear) {
    details.add('birth year match');
  } else if (closeBirthYear) {
    details.add('birth year proximity');
  }

  if (sameDeathYear) {
    details.add('death year match');
  } else if (closeDeathYear) {
    details.add('death year proximity');
  }

  if (sameLastName) {
    details.add('last-name match');
  }

  return details;
}

int _completenessScore(GenealogyPerson person) {
  var score = 0;
  final fields = [
    person.prefix,
    person.firstName,
    person.middleName,
    person.lastName,
    person.nickname,
    person.birthDate,
    person.deathDate,
    person.birthPlace,
    person.currentPlace,
    person.biography,
    person.notes,
  ];

  for (final field in fields) {
    if (field == null) continue;
    if (field is String && field.trim().isEmpty) continue;
    score++;
  }

  if (!inferIsLiving(person)) score++;
  if (person.isPrivate) score++;
  return score;
}

String _displayName(GenealogyPerson person) {
  final parts = <String>[
    if (_normalizedText(person.prefix).isNotEmpty) person.prefix!.trim(),
    if (_normalizedText(person.firstName).isNotEmpty) person.firstName.trim(),
    if (_normalizedText(person.middleName).isNotEmpty)
      person.middleName!.trim(),
    if (_normalizedText(person.lastName).isNotEmpty) person.lastName!.trim(),
    if (_normalizedText(person.suffix).isNotEmpty) person.suffix!.trim(),
  ];

  return parts.isEmpty ? person.fullName : parts.join(' ');
}

String _structuredKey(GenealogyPerson person) {
  final parts = [
    _normalizedText(person.prefix),
    _normalizedText(person.firstName),
    _normalizedText(person.middleName),
    _normalizedText(person.lastName),
    _normalizedText(person.suffix),
  ].where((part) => part.isNotEmpty).toList();

  return parts.join(' ');
}

String _normalizedText(String? value) {
  return normalizeDuplicateName(value ?? '');
}

/// Similarity from an already-computed edit distance, so the distance is
/// paid for once per pair instead of once per consumer.
double _similarityFromDistance(String a, String b, int distance) {
  if (a.isEmpty || b.isEmpty) return 0;
  final maxLen = a.length > b.length ? a.length : b.length;
  if (maxLen == 0) return 0;
  return 1 - (distance / maxLen);
}

int _levenshtein(String a, String b) {
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;

  final prev = List<int>.generate(b.length + 1, (i) => i);
  final curr = List<int>.filled(b.length + 1, 0);

  for (var i = 1; i <= a.length; i++) {
    curr[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      curr[j] = [
        prev[j] + 1,
        curr[j - 1] + 1,
        prev[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
    }
    for (var j = 0; j <= b.length; j++) {
      prev[j] = curr[j];
    }
  }

  return prev[b.length];
}

/// Shared conservative transliteration. Non-Latin scripts are retained rather
/// than erased; decomposed ANSEL and common Latin spellings converge.
String normalizeDuplicateName(String value) {
  var text = value.toLowerCase();
  const groups = {
    'àáâãäåāăą': 'a',
    'çćč': 'c',
    'ďđ': 'd',
    'èéêëēėęě': 'e',
    'ìíîïīı': 'i',
    'ł': 'l',
    'ñńň': 'n',
    'òóôõöøōơ': 'o',
    'ř': 'r',
    'śšş': 's',
    'ť': 't',
    'ùúûüūůư': 'u',
    'ýÿ': 'y',
    'źżž': 'z',
  };
  for (final entry in groups.entries) {
    for (final rune in entry.key.runes) {
      text = text.replaceAll(String.fromCharCode(rune), entry.value);
    }
  }
  return text
      .replaceAll('æ', 'ae')
      .replaceAll('œ', 'oe')
      .replaceAll('ß', 'ss')
      .replaceAll('þ', 'th')
      .replaceAll('ð', 'd')
      .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true), ' ')
      .trim();
}
