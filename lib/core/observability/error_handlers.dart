import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'error_reporter.dart';
import 'error_reporting_observer.dart';

/// Uncaught Flutter and async errors, and the unexpected errors of the cubits,
/// go to `client_error_reports` (admins can read them); the default console
/// output is kept for local debugging.
///
/// Call it before the first cubit exists: each one keeps the observer that was
/// installed when it was created.
void installErrorHandlers(ErrorReporter reporter) {
  Bloc.observer = ErrorReportingObserver(reporter);
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(
      reporter.report(
        details.exception,
        details.stack,
        context: {'kind': 'flutter_error'},
      ),
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(reporter.report(error, stack, context: {'kind': 'uncaught'}));
    return true;
  };
}
