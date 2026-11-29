/// Turns an exception into text safe to show in a snackbar or error body.
///
/// The app's domain errors (validation, merge guards, backup crypto) carry
/// deliberately curated messages — those are surfaced. Everything else
/// (SQL internals, platform channels, stack-bearing exceptions) collapses to
/// a generic message: raw internals say nothing a user can act on and leak
/// implementation details.
String userErrorMessage(Object error) {
  String? curated;
  if (error is ArgumentError) {
    curated = error.message?.toString();
  } else if (error is FormatException) {
    curated = error.message;
  } else if (error is StateError) {
    curated = error.message.toString();
  }
  final trimmed = curated?.trim();
  if (trimmed != null && trimmed.isNotEmpty) {
    return trimmed.endsWith('.') ? trimmed : '$trimmed.';
  }
  if (error is Exception || error is Error) {
    return 'Something went wrong. Please try again.';
  }
  return error.toString();
}
