import 'dart:async';

/// Holds chosen async calls of a fake until the test releases them, in any
/// order, so races (late answers, double taps) are reproduced on purpose.
///
/// Open by default: [pass] only waits after [hold].
class Gate {
  final List<Completer<void>> _waiting = [];
  bool _held = false;

  /// Calls currently waiting, oldest first.
  int get waiting => _waiting.length;

  void hold() => _held = true;

  /// New calls go straight through; the ones already waiting keep waiting.
  void open() => _held = false;

  Future<void> pass() {
    if (!_held) {
      return Future<void>.value();
    }
    final call = Completer<void>();
    _waiting.add(call);
    return call.future;
  }

  /// Lets the waiting call at [index] go on (the oldest by default).
  void release([int index = 0]) => _waiting.removeAt(index).complete();

  /// Makes the waiting call at [index] fail with [error].
  void fail(Object error, [int index = 0]) =>
      _waiting.removeAt(index).completeError(error);
}
