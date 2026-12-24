/// Runs an optional step of the check-out: whatever goes wrong, the desk goes
/// on without its result.
Future<T?> bestEffort<T>(Future<T?> Function() step) async {
  try {
    return await step();
  } catch (_) {
    return null;
  }
}
