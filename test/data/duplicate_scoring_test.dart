// The pure duplicate scorer: parity between the bulk scan and the pairwise
// API, anchor-restricted scanning, and the shared-name context bonus. These
// are the invariants the duplicate page and the GEDCOM importer both rely on.

import 'package:flutter_test/flutter_test.dart';

import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/models/duplicate_scoring.dart';

GenealogyPerson _person(
  String id,
  String firstName, {
  String? lastName,
  DateTime? birthDate,
  DateTime? deathDate,
}) {
  return GenealogyPerson(
    id: id,
    firstName: firstName,
    lastName: lastName,
    displayNameFormat: 'birth_married',
    gender: 'unknown',
    birthDate: birthDate,
    deathDate: deathDate,
    isLiving: deathDate == null,
    isPrivate: false,
    privacyLevel: 0,
    treeId: 'default-tree',
    uuid: 'uuid-$id',
    isDeleted: false,
    createdAt: DateTime(2020, 1, 1),
    updatedAt: DateTime(2020, 1, 1),
  );
}

void main() {
  group('findDuplicateCandidates', () {
    final people = [
      _person('a', 'John', lastName: 'Smith', birthDate: DateTime(1900, 3, 1)),
      _person('b', 'Jon', lastName: 'Smith', birthDate: DateTime(1900, 7, 2)),
      _person('c', 'John', lastName: 'Smith', birthDate: DateTime(1950, 1, 1)),
      _person('d', 'Maria', lastName: 'Garcia'),
      _person('e', 'María', lastName: 'García', birthDate: DateTime(1920)),
    ];

    test('matches the pairwise scorer over every pair', () {
      final expected = <DuplicateCandidate>[];
      for (var i = 0; i < people.length; i++) {
        for (var j = i + 1; j < people.length; j++) {
          final match = scoreDuplicate(people[i], people[j]);
          if (match != null) expected.add(match);
        }
      }
      expect(expected, isNotEmpty);

      final found = findDuplicateCandidates(people);
      expect(found.length, expected.length);
      for (final candidate in expected) {
        expect(
          found.any(
            (c) =>
                c.primary.id == candidate.primary.id &&
                c.duplicate.id == candidate.duplicate.id &&
                c.score == candidate.score,
          ),
          isTrue,
          reason:
              'pair ${candidate.primary.id}/${candidate.duplicate.id} '
              'missing from the bulk scan',
        );
      }
    });

    test('transliteration converges accented spellings', () {
      final found = findDuplicateCandidates(people);
      expect(
        found.any(
          (c) =>
              c.primary.id == 'd' && c.duplicate.id == 'e' ||
              c.primary.id == 'e' && c.duplicate.id == 'd',
        ),
        isTrue,
      );
    });

    test('anchorIds restricts the scan to pairs touching an anchor', () {
      // b and c match each other (Jon/John Smith), but neither is an anchor.
      final anchored = findDuplicateCandidates(people, anchorIds: {'a'});
      for (final candidate in anchored) {
        expect(
          candidate.primary.id == 'a' || candidate.duplicate.id == 'a',
          isTrue,
        );
      }
      expect(
        anchored.any((c) => c.primary.id == 'b' && c.duplicate.id == 'c'),
        isFalse,
      );

      // Without anchors the b/c pair is present.
      expect(
        findDuplicateCandidates(
          people,
        ).any((c) => c.primary.id == 'b' && c.duplicate.id == 'c'),
        isTrue,
      );
    });

    test('shared parent names raise a pair over the threshold', () {
      final pair = [
        _person('p', 'John', lastName: 'Smith'),
        _person('q', 'John', lastName: 'Smyth'),
      ];

      // Similar names alone stay below the review threshold.
      expect(findDuplicateCandidates(pair), isEmpty);

      final contexts = {
        'p': {'mary smith'},
        'q': {'mary smith'},
      };
      final found = findDuplicateCandidates(pair, parentNameContexts: contexts);
      expect(found, hasLength(1));
      expect(found.single.score, greaterThanOrEqualTo(62));
      expect(found.single.matchDetails, contains('fuzzy name match'));
    });

    test('sharedNameCount ignores missing sets and empty names', () {
      expect(sharedNameCount(null, {'a'}), 0);
      expect(sharedNameCount({'a'}, null), 0);
      expect(sharedNameCount({'a', ''}, {'a', ''}), 1);
      expect(sharedNameCount({'a', 'b'}, {'b', 'c'}), 1);
    });
  });

  group('scoreDuplicate', () {
    test('picks the more complete record as primary', () {
      final sparse = _person('sparse', 'John', lastName: 'Smith');
      final rich = _person(
        'rich',
        'John',
        lastName: 'Smith',
        birthDate: DateTime(1900),
      );

      final match = scoreDuplicate(sparse, rich);
      expect(match, isNotNull);
      expect(match!.primary.id, 'rich');
      expect(match.duplicate.id, 'sparse');
    });

    test('never matches wholly unrelated people', () {
      final match = scoreDuplicate(
        _person('x', 'Aristotle', lastName: 'Onassis'),
        _person(
          'y',
          'Wilma',
          lastName: 'Flintstone',
          birthDate: DateTime(1960),
        ),
      );
      expect(match, isNull);
    });
  });
}
