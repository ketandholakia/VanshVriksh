import 'dart:isolate';

/// Runs [computation] on a background isolate and returns its result.
///
/// Used for the CPU-heavy, pure stretches of work (GEDCOM decoding/parsing,
/// pairwise duplicate scoring) that would otherwise block the UI isolate for
/// seconds on large family trees. The computation must be a pure function of
/// its captured inputs: no database, no Flutter bindings, only sendable data.
///
/// Web cannot spawn isolates; consumers import the inline stub there instead.
Future<T> runComputation<T>(T Function() computation) {
  return Isolate.run(computation);
}
