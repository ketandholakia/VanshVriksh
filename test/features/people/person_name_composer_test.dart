// The full-name composition rules of the person form: the auto-compose
// behaviour, the manual-override flag and how the two interact.

import 'package:flutter_test/flutter_test.dart';

import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/features/people/person_name_composer.dart';

GenealogyPerson _person({
  String firstName = 'John',
  String? middleName,
  String? lastName,
}) {
  return GenealogyPerson(
    id: 'p',
    firstName: firstName,
    middleName: middleName,
    lastName: lastName,
    displayNameFormat: 'birth_married',
    gender: 'unknown',
    isLiving: true,
    isPrivate: false,
    privacyLevel: 0,
    treeId: 'default-tree',
    uuid: 'uuid-p',
    isDeleted: false,
    createdAt: DateTime(2020),
    updatedAt: DateTime(2020),
  );
}

void main() {
  group('composeFullName', () {
    test('joins the non-blank parts', () {
      expect(
        PersonNameComposer.composeFullName(
          firstName: 'Ashok',
          middleName: 'Kumar',
          birthSurname: 'Patel',
        ),
        'Ashok Kumar Patel',
      );
      expect(PersonNameComposer.composeFullName(firstName: 'Ashok'), 'Ashok');
    });

    test('returns null when every part is blank', () {
      expect(
        PersonNameComposer.composeFullName(
          firstName: '  ',
          middleName: null,
          birthSurname: '',
        ),
        isNull,
      );
    });
  });

  group('matchesComposed', () {
    test('matches the composed value regardless of surrounding space', () {
      expect(
        PersonNameComposer.matchesComposed(
          '  Ashok Patel ',
          firstName: 'Ashok',
          birthSurname: 'Patel',
        ),
        isTrue,
      );
      expect(
        PersonNameComposer.matchesComposed(
          'Ashok Kumar Patel',
          firstName: 'Ashok',
          birthSurname: 'Patel',
        ),
        isFalse,
      );
    });

    test('with no composable parts only an empty name matches', () {
      expect(PersonNameComposer.matchesComposed('', firstName: ' '), isTrue);
      expect(
        PersonNameComposer.matchesComposed('Something', firstName: ' '),
        isFalse,
      );
    });
  });

  group('override state machine', () {
    test('parts changes compose until the user edits the full name', () {
      final composer = PersonNameComposer();

      expect(
        composer.onPartsChanged(
          currentFullName: '',
          firstName: 'Ashok',
          birthSurname: 'Patel',
        ),
        'Ashok Patel',
      );
      expect(composer.manuallyEdited, isFalse);

      // A part edit while composing still updates the field.
      expect(
        composer.onPartsChanged(
          currentFullName: 'Ashok Patel',
          firstName: 'Ashok',
          middleName: 'K.',
          birthSurname: 'Patel',
        ),
        'Ashok K. Patel',
      );
    });

    test('a direct edit establishes the override', () {
      final composer = PersonNameComposer();

      composer.onFullNameEdited(
        currentFullName: 'Ashok the Great',
        firstName: 'Ashok',
        birthSurname: 'Patel',
      );
      expect(composer.manuallyEdited, isTrue);

      // Part changes no longer rewrite the field.
      expect(
        composer.onPartsChanged(
          currentFullName: 'Ashok the Great',
          firstName: 'Ashok',
          birthSurname: 'Patel',
        ),
        isNull,
      );
    });

    test('editing the full name back to the composed value releases it', () {
      final composer = PersonNameComposer();

      composer.onFullNameEdited(
        currentFullName: 'Ashok the Great',
        firstName: 'Ashok',
        birthSurname: 'Patel',
      );
      composer.onFullNameEdited(
        currentFullName: 'Ashok Patel',
        firstName: 'Ashok',
        birthSurname: 'Patel',
      );
      expect(composer.manuallyEdited, isFalse);

      // And an emptied full name releases it too.
      composer.onFullNameEdited(
        currentFullName: 'Whatever',
        firstName: 'Ashok',
        birthSurname: 'Patel',
      );
      expect(composer.manuallyEdited, isTrue);
      composer.onFullNameEdited(
        currentFullName: '',
        firstName: 'Ashok',
        birthSurname: 'Patel',
      );
      expect(composer.manuallyEdited, isFalse);
    });

    test('a forced re-sync clears the override and returns the text', () {
      final composer = PersonNameComposer();
      composer.onFullNameEdited(
        currentFullName: 'Ashok the Great',
        firstName: 'Ashok',
        birthSurname: 'Patel',
      );

      expect(
        composer.onPartsChanged(
          currentFullName: 'Ashok the Great',
          firstName: 'Ashok',
          birthSurname: 'Patel',
          force: true,
        ),
        'Ashok Patel',
      );
      expect(composer.manuallyEdited, isFalse);
    });

    test('a no-op part change leaves the field alone', () {
      final composer = PersonNameComposer();
      expect(
        composer.onPartsChanged(
          currentFullName: 'Ashok Patel',
          firstName: 'Ashok',
          birthSurname: 'Patel',
        ),
        isNull,
      );

      // Nothing to compose at all.
      expect(
        composer.onPartsChanged(currentFullName: 'Anything', firstName: ''),
        isNull,
      );
    });

    test('resetOverride reports whether an override existed', () {
      final composer = PersonNameComposer();
      expect(composer.resetOverride(), isFalse);

      composer.onFullNameEdited(currentFullName: 'Custom', firstName: 'Ashok');
      expect(composer.resetOverride(), isTrue);
      expect(composer.manuallyEdited, isFalse);
    });
  });

  group('suggestions for relatives', () {
    test(
      'suggestFirstName prefers the recorded name, falls back to first word',
      () {
        expect(
          PersonNameComposer.suggestFirstName(_person(firstName: 'Ashok')),
          'Ashok',
        );
        // Blank first name: the composed full name is just the surname.
        expect(
          PersonNameComposer.suggestFirstName(
            _person(firstName: ' ', lastName: 'Kumar'),
          ),
          'Kumar',
        );
        expect(
          PersonNameComposer.suggestFirstName(_person(firstName: ' ')),
          isNull,
        );
      },
    );

    test(
      'suggestLastName prefers the recorded name, falls back to the last word',
      () {
        expect(
          PersonNameComposer.suggestLastName(_person(lastName: 'Patel')),
          'Patel',
        );
        expect(
          PersonNameComposer.suggestLastName(
            _person(firstName: 'Ravi', middleName: 'Kumar'),
          ),
          'Kumar',
        );
        // A single-word name is its own surname.
        expect(
          PersonNameComposer.suggestLastName(_person(firstName: 'Cher')),
          'Cher',
        );
        expect(
          PersonNameComposer.suggestLastName(_person(firstName: ' ')),
          isNull,
        );
      },
    );
  });
}
