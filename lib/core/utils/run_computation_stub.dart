/// Web fallback for `runComputation`.
///
/// `dart:isolate` cannot spawn isolates on the web, so the computation runs
/// inline on the main isolate there. The web build is a secondary target; the
/// heavy paths this wraps (native file parsing, whole-tree scans) are
/// primarily used on the devices the app ships to.
Future<T> runComputation<T>(T Function() computation) async {
  return computation();
}
