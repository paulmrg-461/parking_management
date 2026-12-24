import 'package:flutter/foundation.dart' show protected;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../error/failure.dart';

/// A [Cubit] that silently ignores late state emissions instead of throwing
/// `StateError: Cannot emit new states after calling close`.
///
/// Cubits live exactly as long as their page: tapping back while a list is
/// loading leaves an in-flight future that resolves after `close()`. Making
/// every call site remember `if (!isClosed)` is error-prone, so the guard
/// belongs in one place.
abstract class ResilientCubit<State> extends Cubit<State> {
  ResilientCubit(super.initialState);

  @override
  void emit(State state) {
    if (isClosed) {
      return;
    }
    super.emit(state);
  }

  /// For an [error] the user only sees as a generic message or an empty
  /// section: hands it to the observer, which reports it. An expected
  /// [Failure] is not an app error.
  @protected
  void reportUnexpected(Object error, StackTrace stackTrace) {
    if (error is! Failure) {
      addError(error, stackTrace);
    }
  }

  /// `onError` callback of an optional read: reports and answers [fallback].
  @protected
  T Function(Object error, StackTrace stackTrace) orElse<T>(T fallback) =>
      (error, stackTrace) {
        reportUnexpected(error, stackTrace);
        return fallback;
      };
}
