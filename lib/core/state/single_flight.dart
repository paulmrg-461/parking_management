import 'resilient_cubit.dart';

/// For cubits that write: one write at a time, and answers built on the state
/// that is on screen when they arrive.
///
/// The guard lives outside the state on purpose: a pull to refresh replaces
/// the state (and its in-progress submission) while the write is running.
mixin SingleFlight<State> on ResilientCubit<State> {
  bool _writing = false;

  bool get isWriting => _writing;

  /// Runs [write], or drops it (`null`) while another one is in flight.
  Future<T?> singleFlight<T extends Object>(Future<T> Function() write) async {
    if (_writing) {
      return null;
    }
    _writing = true;
    try {
      return await write();
    } finally {
      _writing = false;
    }
  }

  /// The state now, or [captured] when a reload took it off the screen.
  S latestOr<S extends State>(S captured) {
    final latest = state;
    return latest is S ? latest : captured;
  }
}
