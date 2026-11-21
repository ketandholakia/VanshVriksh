import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/family_graph.dart';
import '../../data/providers/family_graph_provider.dart';
import '../../core/constants/app_constants.dart';
import '../../data/database/app_database.dart';
import '../../data/providers/relationship_repository_provider.dart';
import 'person_relationship_models.dart';

final peopleListProvider = StreamProvider<List<GenealogyPerson>>((ref) {
  final future = ref.watch(
    familyGraphProvider(AppConstants.defaultTreeId).future,
  );
  return Stream.fromFuture(
    future.then((graph) => graph.people.values.toList()),
  );
});

final personByIdProvider = StreamProvider.family<GenealogyPerson?, String>((
  ref,
  personId,
) {
  final future = ref.watch(familyGraphForPersonProvider(personId).future);
  return Stream.fromFuture(future.then((graph) => graph?.person(personId)));
});

final personRelationshipsProvider = StreamProvider.family<void, String>((
  ref,
  personId,
) {
  final repository = ref.watch(relationshipRepositoryProvider);
  return repository.watchRelationshipsForPerson(personId);
});

final parentsProvider = FutureProvider.family<List<GenealogyPerson>, String>((
  ref,
  personId,
) {
  ref.watch(personRelationshipsProvider(personId));

  return _visibleGraph(ref, personId).then(
    (graph) => graph == null || !graph.contains(personId)
        ? <GenealogyPerson>[]
        : graph.parentsOf(personId),
  );
});

final childrenProvider = FutureProvider.family<List<GenealogyPerson>, String>((
  ref,
  personId,
) {
  ref.watch(personRelationshipsProvider(personId));

  return _visibleGraph(ref, personId).then(
    (graph) => graph == null || !graph.contains(personId)
        ? <GenealogyPerson>[]
        : graph.childrenOf(personId),
  );
});

final spousesProvider = FutureProvider.family<List<GenealogyPerson>, String>((
  ref,
  personId,
) {
  ref.watch(personRelationshipsProvider(personId));

  return _visibleGraph(ref, personId).then(
    (graph) => graph == null || !graph.contains(personId)
        ? <GenealogyPerson>[]
        : graph.spousesOf(personId),
  );
});

final siblingsProvider = FutureProvider.family<List<GenealogyPerson>, String>((
  ref,
  personId,
) {
  ref.watch(personRelationshipsProvider(personId));

  return _visibleGraph(ref, personId).then(
    (graph) => graph == null || !graph.contains(personId)
        ? <GenealogyPerson>[]
        : {
            for (final parent in graph.parentsOf(personId))
              for (final sibling in graph.childrenOf(parent.id))
                if (sibling.id != personId) sibling.id: sibling,
          }.values.toList(),
  );
});

final parentItemsProvider =
    FutureProvider.family<List<PersonRelationItem>, String>((ref, personId) {
      ref.watch(personRelationshipsProvider(personId));

      final repository = ref.watch(relationshipRepositoryProvider);
      return _visibleGraph(ref, personId).then((graph) async {
        if (graph == null || !graph.contains(personId)) {
          return <PersonRelationItem>[];
        }
        final items = await repository.getParentItems(personId);
        return [
          for (final item in items)
            if (graph.person(item.person.id) != null)
              PersonRelationItem(
                person: graph.person(item.person.id)!,
                groupType: item.groupType,
                relationshipId: item.relationshipId,
                relationshipType: item.relationshipType,
              ),
        ];
      });
    });

final spouseItemsProvider =
    FutureProvider.family<List<PersonRelationItem>, String>((ref, personId) {
      ref.watch(personRelationshipsProvider(personId));

      final repository = ref.watch(relationshipRepositoryProvider);
      return _visibleGraph(ref, personId).then((graph) async {
        if (graph == null || !graph.contains(personId)) {
          return <PersonRelationItem>[];
        }
        final items = await repository.getSpouseItems(personId);
        return [
          for (final item in items)
            if (graph.person(item.person.id) != null)
              PersonRelationItem(
                person: graph.person(item.person.id)!,
                groupType: item.groupType,
                relationshipId: item.relationshipId,
                relationshipType: item.relationshipType,
              ),
        ];
      });
    });

final childItemsProvider =
    FutureProvider.family<List<PersonRelationItem>, String>((ref, personId) {
      ref.watch(personRelationshipsProvider(personId));

      final repository = ref.watch(relationshipRepositoryProvider);
      return _visibleGraph(ref, personId).then((graph) async {
        if (graph == null || !graph.contains(personId)) {
          return <PersonRelationItem>[];
        }
        final items = await repository.getChildItems(personId);
        return [
          for (final item in items)
            if (graph.person(item.person.id) != null)
              PersonRelationItem(
                person: graph.person(item.person.id)!,
                groupType: item.groupType,
                relationshipId: item.relationshipId,
                relationshipType: item.relationshipType,
              ),
        ];
      });
    });

final siblingItemsProvider =
    FutureProvider.family<List<PersonRelationItem>, String>((ref, personId) {
      ref.watch(personRelationshipsProvider(personId));

      final repository = ref.watch(relationshipRepositoryProvider);
      return _visibleGraph(ref, personId).then((graph) async {
        if (graph == null || !graph.contains(personId)) {
          return <PersonRelationItem>[];
        }
        final items = await repository.getSiblingItems(personId);
        return [
          for (final item in items)
            if (graph.person(item.person.id) != null)
              PersonRelationItem(
                person: graph.person(item.person.id)!,
                groupType: item.groupType,
                relationshipId: item.relationshipId,
                relationshipType: item.relationshipType,
              ),
        ];
      });
    });

Future<FamilyGraph?> _visibleGraph(Ref ref, String personId) =>
    ref.watch(familyGraphForPersonProvider(personId).future);
