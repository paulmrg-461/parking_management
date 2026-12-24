import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/observability/client_error_sink.dart';
import 'package:parking_management/core/observability/error_handlers.dart';
import 'package:parking_management/core/observability/error_reporter.dart';
import 'package:parking_management/core/storage/hive_encryption.dart';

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

  void fail(Object error, [StackTrace? stack]) =>
      addError(error, stack ?? StackTrace.current);
}

/// What a failed cast prints in the browser: the value comes first.
class _WebTypeError extends TypeError {
  @override
  String toString() =>
      "TypeError: \"ABC123\": type 'String' is not a subtype of type 'int'";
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

  test('Security: no error can carry a plate in its message', () {
    const row = '{"plate":"ABC123"}';
    final errors = <Object>[
      const FormatException('bad', row),
      const FormatException('Unexpected token in $row'),
      ArgumentError.value('ABC123', 'plate', 'not valid'),
      JsonUnsupportedObjectError(const {'plate': 'ABC123'}, cause: row),
      HiveEncryptionError('sync_outbox', const FormatException('bad', row)),
      const FileSystemException('Cannot open', '/tmp/ABC123.jpg'),
      Exception('duplicate key (plate)=(ABC123)'),
      _WebTypeError(),
    ];

    for (final error in errors) {
      sink.sent.clear();
      now = now.add(const Duration(minutes: 1));
      cubit.fail(error);

      final report = sink.sent.single;
      expect(report.message, isNot(contains('ABC123')), reason: '$error');
      expect(report.message, isNotEmpty);
      expect(report.context, {'kind': 'bloc'});
    }
  });

  test('Success: errors that only name types keep their message', () {
    cubit
      ..fail(HiveError('Box not found.'))
      ..fail(_WebTypeError());

    expect(sink.sent.first.message, 'HiveError: Box not found.');
    expect(
      sink.sent.last.message,
      contains("type 'String' is not a subtype of type 'int'"),
    );
  });

  test('Security: the header of a browser stack is dropped', () {
    cubit.fail(
      StateError('boom'),
      StackTrace.fromString(
        'SyntaxError: Unexpected token in {"plate":"ABC123"}\n'
        '    at JSON.parse (<anonymous>)\n    at main.dart.js:1:2',
      ),
    );

    expect(sink.sent.single.stack, startsWith('    at JSON.parse'));
    expect(sink.sent.single.stack, isNot(contains('ABC123')));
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
