import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/models/family_graph.dart';
import 'package:vanshvriksh/data/models/person_lifespan_policy.dart';
import 'package:vanshvriksh/features/settings/app_settings_provider.dart';
import 'package:vanshvriksh/features/settings/display_formatters.dart';
import 'package:vanshvriksh/features/tree/chart_canvas.dart';

final reference = DateTime(2026, 11, 21);

GenealogyPerson privacyPerson(
  String id, {
  bool living = true,
  bool private = false,
}) => GenealogyPerson(
  id: id,
  firstName: id,
  gender: 'male',
  displayNameFormat: 'birth_married',
  isLiving: living,
  isPrivate: private,
  privacyLevel: 0,
  treeId: 'tree',
  uuid: 'uuid-$id',
  isDeleted: false,
  createdAt: reference,
  updatedAt: reference,
);

FamilyGraph privacyGraph({
  TreeVisibilityScope scope = TreeVisibilityScope.owner,
}) {
  final living = privacyPerson('Parent').copyWith(
    birthDate: Value(DateTime(1980)),
    birthPlace: const Value('Secret city'),
    notes: const Value('Secret notes'),
    medicalNotes: const Value('Secret health'),
    profilePhotoPath: const Value('/secret/photo.jpg'),
  );
  return FamilyGraph.build(
    people: {
      living.id: living,
      'Private': privacyPerson('Private', private: true),
      'Child': privacyPerson('Child', living: false),
    },
    families: [
      FamiliesV2Data(
        id: 'f',
        treeId: 'tree',
        husbandId: 'Parent',
        wifeId: 'Private',
        marriageDate: DateTime(2000),
        notes: 'Private union details',
        wifeTookHusbandName: false,
        husbandTookWifeName: false,
        hyphenatedSurname: false,
        noNameChange: false,
        wifeRevertedToMaiden: false,
        husbandRevertedName: false,
        relationshipType: 'marriage',
        isPrimaryMarriage: false,
        isDeleted: false,
        createdAt: reference,
        updatedAt: reference,
      ),
    ],
    childLinks: [
      FamilyChildrenV2Data(
        id: 'c',
        familyId: 'f',
        childId: 'Child',
        relationshipType: 'biological',
        isDeleted: false,
        createdAt: reference,
        updatedAt: reference,
      ),
    ],
    scope: scope,
    now: reference,
  );
}

void main() {
  group('canonical lifespan inference', () {
    test('blank dates and recent births are potentially living', () {
      expect(inferIsLiving(privacyPerson('unknown'), now: reference), isTrue);
      expect(
        inferIsLiving(
          privacyPerson('recent').copyWith(birthDate: Value(DateTime(2020))),
          now: reference,
        ),
        isTrue,
      );
    });
    test(
      'explicit deceased and partial death evidence override living flag',
      () {
        expect(
          inferIsLiving(privacyPerson('dead', living: false), now: reference),
          isFalse,
        );
        for (final qualifier in ['ABT 1995', 'BEF 2000']) {
          expect(
            inferIsLiving(
              privacyPerson(
                'dead',
              ).copyWith(deathDateQualifier: Value(qualifier)),
              now: reference,
            ),
            isFalse,
          );
        }
        expect(
          inferIsLiving(
            privacyPerson('dead').copyWith(deathDate: Value(DateTime(1995))),
            now: reference,
          ),
          isFalse,
        );
      },
    );
    test(
      '110 is inclusive; older births and extractable birth years are deceased',
      () {
        for (final year in [1915, 1916, 1917]) {
          expect(
            inferIsLiving(
              privacyPerson('age').copyWith(birthDate: Value(DateTime(year))),
              now: reference,
            ),
            year >= 1916,
          );
        }
        expect(
          inferIsLiving(
            privacyPerson(
              'old',
            ).copyWith(birthDateQualifier: const Value('ABT 1800')),
            now: reference,
          ),
          isFalse,
        );
      },
    );
    test('death and undated burial events are folded before redaction', () {
      for (final type in ['DEAT', 'death', 'BURI', 'burial']) {
        final graph = FamilyGraph.build(
          people: {'p': privacyPerson('p')},
          families: [],
          childLinks: [],
          scope: TreeVisibilityScope.publicLink,
          now: reference,
          events: [
            Event(
              id: 'e',
              personId: 'p',
              eventType: type,
              dateDisplay: 'ABT 1995',
              isPrimary: true,
              createdAt: reference,
              updatedAt: reference,
            ),
          ],
        );
        expect(graph.contains('p'), isTrue);
        expect(inferIsLiving(graph.person('p')!, now: reference), isFalse);
      }
    });
  });

  test('trusted scopes keep full living and private data', () {
    for (final scope in [
      TreeVisibilityScope.owner,
      TreeVisibilityScope.collaborator,
      TreeVisibilityScope.gedcomExportFull,
    ]) {
      final graph = privacyGraph(scope: scope);
      expect(graph.personCount, 3);
      expect(graph.person('Parent')!.birthPlace, 'Secret city');
      expect(graph.node('Parent')!.isRedacted, isFalse);
    }
  });
  test(
    'shared nodes retain edges but no sensitive person or family fields',
    () {
      final graph = privacyGraph(scope: TreeVisibilityScope.sharedViewer);
      final person = graph.person('Parent')!;
      expect(graph.node('Parent')!.isRedacted, isTrue);
      expect(person.birthDate, isNull);
      expect(person.birthPlace, isNull);
      expect(person.notes, isNull);
      expect(person.medicalNotes, isNull);
      expect(person.profilePhotoPath, isNull);
      expect(person.uuid, isEmpty);
      expect(graph.parentsOf('Child').map((p) => p.id), ['Parent']);
      expect(graph.childrenOf('Parent').map((p) => p.id), ['Child']);
      expect(graph.contains('Private'), isFalse);
      expect(graph.spousesOf('Parent'), isEmpty);
      expect(graph.partnerIdsOf('f'), ['Parent']);
      expect(graph.familyById('f')!.wifeId, isNull);
      expect(graph.familyById('f')!.notes, isNull);
      expect(graph.familyById('f')!.marriageDate, isNull);
      expect(graph.familiesAmong(graph.people.keys.toSet()).single.childIds, [
        'Child',
      ]);
      expect(
        graph.forScope(TreeVisibilityScope.owner).person('Parent')!.notes,
        isNull,
      );
    },
  );
  test('public excludes living and private nodes and dangling families', () {
    final graph = privacyGraph(scope: TreeVisibilityScope.publicLink);
    expect(graph.people.keys, ['Child']);
    expect(graph.parentsOf('Child'), isEmpty);
    expect(graph.familyById('f'), isNull);
    expect(graph.childLinkType('f', 'Child'), isNull);
  });
  test(
    'restricted privacyLevel and soft-deleted people cannot re-enter indexes',
    () {
      final graph = FamilyGraph.build(
        people: {
          'restricted': privacyPerson(
            'restricted',
            living: false,
          ).copyWith(privacyLevel: 1),
          'deleted': privacyPerson('deleted').copyWith(isDeleted: true),
        },
        families: [],
        childLinks: [],
        scope: TreeVisibilityScope.sharedViewer,
      );
      expect(graph.people, isEmpty);
    },
  );
  test('year-hiding does not leak age', () {
    final text = formatLifespanForDisplay(
      DateTime(2000),
      null,
      DateDisplayFormat.yearOnly,
      isLiving: true,
      hideYearsForLiving: true,
    );
    expect(text, isNot(contains('2000')));
    expect(text, isNot(contains('Age')));
  });
  testWidgets(
    'chart card cannot reveal redacted dates with display hiding off',
    (tester) async {
      final person = privacyGraph(
        scope: TreeVisibilityScope.sharedViewer,
      ).person('Parent')!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              height: 150,
              child: ChartPersonCard(
                person: person,
                isRoot: false,
                dateFormat: DateDisplayFormat.yearOnly,
                hideYearsForLiving: false,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Parent'), findsOneWidget);
      expect(find.textContaining('1980'), findsNothing);
      expect(find.textContaining('Secret'), findsNothing);
    },
  );
}
