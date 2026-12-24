import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/observability/client_error_sink.dart';
import 'package:parking_management/core/observability/error_handlers.dart';
import 'package:parking_management/core/observability/error_reporter.dart';

class _Sink implements ClientErrorSink {
  final sent =
      <({String message, String? stack, Map<String, Object?> context})>[];

  @override
  Future<void> send({
    required String platform,
    required String message,
    String? stack,
    Map<String, Object?> context = const {},
  }) async => sent.add((message: message, stack: stack, context: context));
}

class _PlateCubit extends Cubit<String> {
  _PlateCubit() : super('ABC123');

  void fail(Object error) => addError(error, StackTrace.current);
}

void main() {
  late _Sink sink;
  late DateTime now;
  late _PlateCubit cubit;

  setUp(() {
    final observer = Bloc.observer;
    final onFlutterError = FlutterError.onError;
    final onPlatformError = PlatformDispatcher.instance.onError;
    addTearDown(() {
      Bloc.observer = observer;
      FlutterError.onError = onFlutterError;
      PlatformDispatcher.instance.onError = onPlatformError;
    });
    sink = _Sink();
    now = DateTime.utc(2026);
    installErrorHandlers(ErrorReporter(sink, clock: () => now, enabled: true));
    cubit = _PlateCubit();
    addTearDown(cubit.close);
  });

  test('Success: an unexpected cubit error is reported with its stack', () {
    cubit.fail(StateError('boom'));

    expect(sink.sent.single.message, contains('boom'));
    expect(sink.sent.single.stack, isNotEmpty);
  });

  test('Failure: an expected Failure is never reported', () {
    cubit
      ..fail(const ValidationFailure('no', 'DuplicatePlateError'))
      ..fail(const NetworkFailure('offline'));

    expect(sink.sent, isEmpty);
  });

  test('Security: neither the state nor the parsed text is sent', () {
    cubit
      ..fail(StateError('boom'))
      ..fail(const FormatException('bad', '{"plate":"ABC123"}'))
      ..fail(const FormatException('Unexpected token in {"plate":"ABC123"}'));

    expect(sink.sent, hasLength(2));
    for (final report in sink.sent) {
      expect(report.message, isNot(contains('ABC123')));
      expect(report.context, {'kind': 'bloc'});
    }
  });

  test('Security: an emit after close is reported once', () async {
    await cubit.close();

    try {
      cubit.emit('XYZ999');
      fail('emit must rethrow');
    } on StateError catch (error, stack) {
      // What the engine does with an error nobody caught.
      PlatformDispatcher.instance.onError!(error, stack);
    }

    expect(sink.sent, hasLength(1));
  });

  test('Success: the throttle covers cubit errors', () {
    cubit
      ..fail(StateError('boom'))
      ..fail(StateError('boom'));
    expect(sink.sent, hasLength(1));

    now = now.add(const Duration(seconds: 31));
    cubit.fail(StateError('boom'));

    expect(sink.sent, hasLength(2));
  });
}
