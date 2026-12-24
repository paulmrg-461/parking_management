import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive_ce/hive_ce.dart';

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
        _withoutData(error),
        StackTrace.fromString(_framesOf(stackTrace)),
        context: {'kind': 'bloc'},
      ),
    );
  }

  /// Many errors print the value they choked on (a row, a path, an argument),
  /// so only messages known to name types or fixed texts are sent; of any
  /// other error, just its type. The stack tells where it happened.
  static Object _withoutData(Object error) => switch (error) {
    StateError() || HiveError() || TimeoutException() => error,
    TypeError() => 'TypeError: ${_cast.stringMatch('$error') ?? _withheld}',
    _ => '${error.runtimeType}: $_withheld',
  };

  static const _withheld = 'details withheld';

  /// In the browser the failed value comes before this text.
  static final _cast = RegExp("type '[^']*' is not a subtype of type '[^']*'");

  /// Browser stacks start with the message of the error.
  static String _framesOf(StackTrace stackTrace) => '$stackTrace'.replaceFirst(
    RegExp(r'^\w*(Error|Exception)\b[\s\S]*?\n(?=\s+at )'),
    '',
  );
}
