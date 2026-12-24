import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../error/failure.dart';
import 'error_reporter.dart';

/// Sends to [ErrorReporter] the unexpected errors a cubit hands to `addError`:
/// nobody else sees them. An expected [Failure] is part of the flow and is
/// never reported.
///
/// An error thrown inside `emit` is also rethrown to the global handlers; both
/// reports have the same fingerprint, so the reporter's throttle sends one.
class ErrorReportingObserver extends BlocObserver {
  const ErrorReportingObserver(this._reporter);

  final ErrorReporter _reporter;

  @override
  void onError(BlocBase<dynamic> bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    if (error is Failure) {
      return;
    }
    // Never the bloc or its state: they hold plates and customer data.
    unawaited(
      _reporter.report(
        _withoutSource(error),
        stackTrace,
        context: {'kind': 'bloc'},
      ),
    );
  }

  /// `FormatException` prints the text it could not parse, which may be a
  /// customer record or an answer of the assistant.
  static Object _withoutSource(Object error) => error is FormatException
      ? const FormatException('Malformed data')
      : error;
}
