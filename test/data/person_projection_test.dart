import '../support/test_database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanshvriksh/data/database/app_database.dart';
import 'package:vanshvriksh/data/models/family_graph.dart';
import 'package:vanshvriksh/data/models/person_lifespan_policy.dart';
import 'package:vanshvriksh/data/models/person_projection.dart';
import 'package:vanshvriksh/data/models/person_save_data.dart';
import 'package:vanshvriksh/data/providers/database_provider.dart';
import 'package:vanshvriksh/data/providers/family_graph_provider.dart';
import 'package:vanshvriksh/data/providers/genealogy_repository_provider.dart';
import 'package:vanshvriksh/data/providers/person_save_service_provider.dart';
import 'package:vanshvriksh/data/repositories/genealogy_repository.dart';
import 'package:vanshvriksh/data/repositories/relationship_repository.dart';
import 'package:vanshvriksh/data/services/person_save_service.dart';
import 'package:vanshvriksh/features/people/person_profile_page.dart';
import 'package:vanshvriksh/features/people/person_form_page.dart';
import 'family_privacy_test.dart' show privacyPerson, reference;

FamilyGraph graphFor(
  GenealogyPerson person, {
  TreeVisibilityScope scope = TreeVisibilityScope.owner,
  Iterable<Event> events = const [],
}) => FamilyGraph.build(
  people: {person.id: person},
  families: [],
  childLinks: [],
  scope: scope,
  now: reference,
  events: events,
);

void main() {
  test('typed evidence, precedence and conservative threshold', () {
    final person = privacyPerson('p');
    for (final p in [
      person.copyWith(isLiving: false),
      person.copyWith(deathDate: Value(DateTime(2000))),
      person.copyWith(deathDateQualifier: const Value('BEF 2000')),
      person.copyWith(deathPlace: const Value('London')),
    ]) {
      final a = assessLifespan(p, now: reference);
      expect(a.reason, LifespanReason.explicitDeath);
      expect(a.hasRecordedDeathEvidence, isTrue);
    }
    for (final type in [
      'DEAT',
      'death',
      'BURI',
      'burial',
      'CREM',
      'cremation',
    ]) {
      final event = Event(
        id: type,
        personId: 'p',
        eventType: type,
        isPrimary: false,
        createdAt: reference,
        updatedAt: reference,
      );
      final a = assessLifespan(person, events: [event], now: reference);
      expect(
        a.reason,
        ['DEAT', 'death'].contains(type)
            ? LifespanReason.deathEvent
            : LifespanReason.burialOrCremationEvent,
      );
      expect(a.isLiving, isFalse);
      expect(a.hasRecordedDeathEvidence, isTrue);
      expect(
        graphFor(
          person,
          events: [event],
        ).forScope(TreeVisibilityScope.sharedViewer).node('p')!.lifespan.reason,
        a.reason,
      );
    }
    for (final year in [null, reference.year - 110, reference.year - 10]) {
      expect(
        assessLifespan(
          person.copyWith(
            birthDate: Value(year == null ? null : DateTime(year)),
          ),
          now: reference,
        ).reason,
        LifespanReason.potentiallyLiving,
      );
    }
    final old = person.copyWith(
      birthDate: Value(DateTime(reference.year - 120)),
    );
    final a = assessLifespan(old, now: reference);
    expect(a.reason, LifespanReason.ageThreshold);
    expect(a.isLiving, isFalse);
    expect(a.hasRecordedDeathEvidence, isFalse);
    final g = graphFor(old);
    expect(g.node('p')!.lifespan.reason, LifespanReason.ageThreshold);
    expect(g.person('p')!.toCompanion(false).isLiving.value, isTrue);
    for (final scope in TreeVisibilityScope.values) {
      final node = g.forScope(scope).node('p')!;
      expect(node.isRedacted, isFalse);
      expect(node.lifespan.reason, LifespanReason.ageThreshold);
    }
  });

  group('SQLite write boundary', () {
    late AppDatabase db;
    late GenealogyRepository repository;
    late String id;
    setUp(() async {
      db = await createTestDatabase();
      repository = GenealogyRepository(db);
      id = await repository.addPerson(
        treeId: 'default-tree',
        firstName: 'Original',
        gender: 'male',
        birthPlace: 'Secret city',
        notes: 'Secret notes',
      );
    });
    tearDown(() => db.close());

    test(
      'saving an owner age projection does not create recorded death evidence',
      () async {
        await repository.updatePerson(
          GenealogyPersonsCompanion(
            id: Value(id),
            birthDate: Value(DateTime(DateTime.now().year - 120)),
          ),
        );
        final graph = await RelationshipRepository(
          db,
        ).loadFamilyGraph('default-tree');
        final source = graph.node(id)!;
        expect(source.lifespan.reason, LifespanReason.ageThreshold);
        final changes = source.person
            .toCompanion(false)
            .copyWith(firstName: const Value('Edited'));
        await PersonSaveService(db).updatePerson(changes, source: source);
        final row = await repository.getPersonById(id);
        expect(row!.isLiving, isTrue);
        expect(assessLifespan(row).reason, LifespanReason.ageThreshold);
      },
    );

    for (final scope in TreeVisibilityScope.values.where(
      (s) =>
          s != TreeVisibilityScope.owner &&
          s != TreeVisibilityScope.collaborator,
    )) {
      test(
        '$scope rejects writes even without projection provenance',
        () async {
          final scoped = GenealogyRepository(db, scope: scope);
          final changes = GenealogyPersonsCompanion(
            id: Value(id),
            firstName: const Value('Overwritten'),
          );
          await expectLater(
            scoped.updatePerson(changes),
            throwsA(isA<ReadOnlyProjectionException>()),
          );
          await expectLater(
            scoped.addPerson(
              treeId: 'default-tree',
              firstName: 'New',
              gender: 'male',
            ),
            throwsA(isA<ReadOnlyProjectionException>()),
          );
          expect((await repository.getPersonById(id))!.firstName, 'Original');
        },
      );
    }

    test('redacted and non-editor sources cannot overwrite a row', () async {
      for (final scope in [
        TreeVisibilityScope.sharedViewer,
        TreeVisibilityScope.gedcomExportIncludeLiving,
        TreeVisibilityScope.gedcomExportFull,
      ]) {
        final graph = await RelationshipRepository(
          db,
        ).loadFamilyGraph('default-tree', scope: scope);
        final source = graph.node(id)!;
        final changes = GenealogyPersonsCompanion(
          id: Value(id),
          firstName: const Value('Overwritten'),
        );
        expect(source.canEdit, isFalse);
        await expectLater(
          repository.updatePerson(changes, source: source),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        await expectLater(
          PersonSaveService(db).updatePerson(changes, source: source),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        expect(
          () => graph.person(id)!.toCompanion(false),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        expect(
          () => graph
              .person(id)!
              .copyWith(firstName: 'Changed')
              .toCompanion(false),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        expect(
          () => graph.person(id)!.copyWithCompanion(changes).toCompanion(false),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        expect(
          () => graph.person(id)!.toColumns(false),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        final row = await repository.getPersonById(id);
        expect(row!.firstName, 'Original');
        expect(row.birthPlace, 'Secret city');
        expect(row.notes, 'Secret notes');
      }
    });

    test(
      'provider-scoped repository/service reject provenance-free writes',
      () async {
        final c = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            treeVisibilityScopeProvider.overrideWithValue(
              TreeVisibilityScope.sharedViewer,
            ),
          ],
        );
        addTearDown(c.dispose);
        await expectLater(
          c
              .read(genealogyRepositoryProvider)
              .updatePerson(
                GenealogyPersonsCompanion(
                  id: Value(id),
                  notes: const Value(null),
                ),
              ),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        expect(
          () => c
              .read(personSaveServiceProvider)
              .createPersonAsParent(
                treeId: 'default-tree',
                person: const PersonSaveData(firstName: 'New', gender: 'male'),
                childId: id,
              ),
          throwsA(isA<ReadOnlyProjectionException>()),
        );
        expect((await repository.getPersonById(id))!.notes, 'Secret notes');
      },
    );

    test(
      'owner and collaborator partial updates succeed; source IDs must match',
      () async {
        for (final scope in [
          TreeVisibilityScope.owner,
          TreeVisibilityScope.collaborator,
        ]) {
          final graph = await RelationshipRepository(
            db,
          ).loadFamilyGraph('default-tree', scope: scope);
          final source = graph.node(id)!;
          expect(source.canEdit, isTrue);
          expect(
            await PersonSaveService(db, scope: scope).updatePerson(
              GenealogyPersonsCompanion(
                id: Value(id),
                firstName: const Value('Edited'),
              ),
              source: source,
            ),
            isTrue,
          );
          await expectLater(
            repository.updatePerson(
              const GenealogyPersonsCompanion(id: Value('other')),
              source: source,
            ),
            throwsArgumentError,
          );
        }
        expect((await repository.getPersonById(id))!.notes, 'Secret notes');
      },
    );

    testWidgets('shared profile exposes no edit/delete/add actions', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            treeVisibilityScopeProvider.overrideWithValue(
              TreeVisibilityScope.sharedViewer,
            ),
          ],
          child: MaterialApp(home: PersonProfilePage(personId: id)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Original'), findsWidgets);
      expect(find.byTooltip('Edit'), findsNothing);
      expect(find.byTooltip('Add family relation'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Delete'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() => db.close());
    });

    testWidgets('direct shared edit route is read-only', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            treeVisibilityScopeProvider.overrideWithValue(
              TreeVisibilityScope.sharedViewer,
            ),
          ],
          child: MaterialApp(home: PersonFormPage(personId: id)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('This profile cannot be edited.'), findsOneWidget);
      expect(find.text('Save Person'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() => db.close());
    });
  });
}
