import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/family_graph.dart';
import 'database_provider.dart';
import 'genealogy_repository_provider.dart';
import 'relationship_repository_provider.dart';

import 'tree_visibility_scope_provider.dart';
export 'tree_visibility_scope_provider.dart';
import '../models/person_projection.dart';

final personProjectionProvider =
    FutureProvider.family<PersonProjection?, String>((ref, id) async {
      final graph = await ref.watch(familyGraphForPersonProvider(id).future);
      return graph?.node(id);
    });

final familyGraphProvider = FutureProvider.family<FamilyGraph, String>((
  ref,
  treeId,
) async {
  final db = ref.watch(databaseProvider);
  final subscription = db
      .tableUpdates(
        TableUpdateQuery.onAllTables([
          db.genealogyPersons,
          db.familiesV2,
          db.familyChildrenV2,
          db.events,
        ]),
      )
      .listen((_) => ref.invalidateSelf());
  ref.onDispose(subscription.cancel);
  return ref
      .watch(relationshipRepositoryProvider)
      .loadFamilyGraph(treeId, scope: ref.watch(treeVisibilityScopeProvider));
});

final familyGraphForPersonProvider =
    FutureProvider.family<FamilyGraph?, String>((ref, personId) async {
      final person = await ref
          .watch(genealogyRepositoryProvider)
          .getPersonById(personId);
      if (person == null || person.isDeleted) return null;
      return ref.watch(familyGraphProvider(person.treeId).future);
    });

/// Side tables must not bypass the person graph's privacy projection. No media
/// visibility column exists yet, so all media is conservatively non-public.
final personRelatedDataAllowedProvider = FutureProvider.family<bool, String>((
  ref,
  personId,
) async {
  final graph = await ref.watch(familyGraphForPersonProvider(personId).future);
  return graph != null &&
      graph.contains(personId) &&
      !graph.isRedacted(personId);
});
