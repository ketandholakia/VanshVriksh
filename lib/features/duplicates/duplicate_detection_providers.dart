import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/run_computation.dart'
    if (dart.library.html) '../../core/utils/run_computation_stub.dart';
import '../../data/database/app_database.dart';
import '../../data/models/duplicate_scoring.dart';
import '../../data/providers/genealogy_repository_provider.dart';

/// Runs the pairwise duplicate scan on a background isolate.
///
/// The isolate closure MUST be created here, in a top-level function: a
/// closure created inside the provider body would capture the provider's
/// context, which includes the repository and its database handle —
/// unsendable across isolates.
Future<List<DuplicateCandidate>> _scanDuplicatesInBackground(
  List<GenealogyPerson> people,
) {
  return runComputation(() => findDuplicateCandidates(people));
}

/// All duplicate candidates in the default tree, highest score first.
///
/// The pairwise scan itself is pure CPU over the person list — a tree of a
/// few thousand people would otherwise freeze the UI for the whole pass — so
/// it runs on a background isolate and only the (typically few) matches
/// trigger merge-preview queries.
final duplicateCandidatesProvider = FutureProvider<List<DuplicateCandidate>>((
  ref,
) async {
  final repository = ref.watch(genealogyRepositoryProvider);
  final people = await repository.getPeopleByTree(AppConstants.defaultTreeId);
  final markers = await repository.getDuplicateMarkers(
    AppConstants.defaultTreeId,
  );

  final matches = await _scanDuplicatesInBackground(people);

  final markedPairs = <String>{
    for (final marker in markers)
      ([marker.personAId, marker.personBId]..sort()).join(':'),
  };

  final candidates = <DuplicateCandidate>[];
  for (final match in matches) {
    final preview = await repository.getMergePreview(
      survivorId: match.primary.id,
      duplicateId: match.duplicate.id,
    );
    final pair = ([match.primary.id, match.duplicate.id]..sort()).join(':');
    candidates.add(
      DuplicateCandidate(
        primary: match.primary,
        duplicate: match.duplicate,
        score: match.score,
        reason: match.reason,
        matchDetails: match.matchDetails,
        preview: preview,
        isMarked: markedPairs.contains(pair),
      ),
    );
  }

  candidates.sort((a, b) {
    final scoreCompare = b.score.compareTo(a.score);
    if (scoreCompare != 0) return scoreCompare;
    return duplicateDisplayName(
      a.primary,
    ).compareTo(duplicateDisplayName(b.primary));
  });

  return candidates;
});
