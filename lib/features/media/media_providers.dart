import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/database/app_database.dart';
import '../../data/providers/media_repository_provider.dart';
import '../../data/providers/family_graph_provider.dart';

final mediaByPersonProvider = StreamProvider.family<List<MediaItem>, String>((
  ref,
  personId,
) async* {
  final repository = ref.watch(mediaRepositoryProvider);
  if (!await ref.watch(personRelatedDataAllowedProvider(personId).future)) {
    yield <MediaItem>[];
    return;
  }
  yield* repository.watchMediaByPerson(personId);
});
