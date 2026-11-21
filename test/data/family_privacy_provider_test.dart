import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/models/family_graph.dart';
import 'package:vanshvriksh/data/providers/database_provider.dart';
import 'package:vanshvriksh/data/providers/family_graph_provider.dart';
import 'package:vanshvriksh/data/repositories/genealogy_repository.dart';
import 'package:vanshvriksh/data/repositories/relationship_repository.dart';
import 'package:vanshvriksh/features/gedcom/gedcom_exporter.dart';
import 'package:vanshvriksh/features/people/people_providers.dart';
import 'package:vanshvriksh/features/tree/tree_providers.dart';
import 'package:vanshvriksh/features/person_facts/person_facts_providers.dart';

import '../support/test_database.dart';

void main() {
  late AppDatabase db;
  late String livingId;
  late String privateId;
  setUp(() async {
    db = await createTestDatabase();
    final people = GenealogyRepository(db);
    livingId = await people.addPerson(
      treeId: 'default-tree',
      firstName: 'Visible',
      gender: 'male',
      birthDate: DateTime(1980),
      notes: 'Secret note',
    );
    privateId = await people.addPerson(
      treeId: 'default-tree',
      firstName: 'Private',
      gender: 'female',
      isPrivate: true,
    );
    await RelationshipRepository(db).addSpouseRelationship(
      treeId: 'default-tree',
      personAId: livingId,
      personBId: privateId,
    );
  });
  tearDown(() => db.close());

  ProviderContainer container(TreeVisibilityScope scope) {
    final value = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        treeVisibilityScopeProvider.overrideWithValue(scope),
      ],
    );
    addTearDown(value.dispose);
    // Riverpod 3 pauses unobserved StreamProviders. Mirror the widget's watch.
    value.listen(personByIdProvider(livingId), (_, _) {});
    value.listen(personByIdProvider(privateId), (_, _) {});
    value.listen(eventsByPersonProvider(livingId), (_, _) {});
    return value;
  }

  test(
    'profile, relationships and chart roots inherit shared redaction',
    () async {
      final c = container(TreeVisibilityScope.sharedViewer);
      final person = await c.read(personByIdProvider(livingId).future);
      expect(person!.birthDate, isNull);
      expect(person.notes, isNull);
      expect(await c.read(personByIdProvider(privateId).future), isNull);
      expect(await c.read(spouseItemsProvider(livingId).future), isEmpty);
      final chart = await c.read(basicFamilyTreeProvider(livingId).future);
      expect(chart!.rootPerson.notes, isNull);
      expect(chart.spouses, isEmpty);
      expect(await c.read(basicFamilyTreeProvider(privateId).future), isNull);
      expect(await c.read(eventsByPersonProvider(livingId).future), isEmpty);
    },
  );
  test('public chart cannot fall back to a raw living root', () async {
    final c = container(TreeVisibilityScope.publicLink);
    expect(await c.read(basicFamilyTreeProvider(livingId).future), isNull);
    expect(await c.read(personByIdProvider(livingId).future), isNull);
  });
  test(
    'repository folds undated burial and exporter uses same evidence',
    () async {
      await db
          .into(db.events)
          .insert(
            EventsCompanion.insert(
              id: 'burial',
              personId: livingId,
              eventType: 'burial',
              dateDisplay: const Value('BEF 2000'),
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          );
      final graph = await RelationshipRepository(
        db,
      ).loadFamilyGraph('default-tree', scope: TreeVisibilityScope.publicLink);
      expect(graph.person(livingId), isNotNull);
      final output = await const GedcomExporter().exportTree(
        db,
        'default-tree',
      );
      expect(output, contains('1 NAME Visible'));
      expect(output, contains('1 DEAT Y'));
      expect(output, isNot(contains('1 NAME Private')));
    },
  );
}
