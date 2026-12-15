import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/config/app_config.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/notifications/infrastructure/push_service.dart';

import '../../../helpers/fake_notification_repository.dart';

const _config = AppConfig(
  appName: 'test',
  supabaseUrl: 'http://localhost:8000',
  supabaseAnonKey: 'anon',
  fcmEnabled: true,
  firebaseApiKey: 'k',
  firebaseAppId: 'a',
  firebaseMessagingSenderId: 's',
  firebaseProjectId: 'p',
);

class _Tokens implements PushTokenSource {
  String? value = 'fcm-1';
  int requests = 0;
  final refresh = StreamController<String>.broadcast();

  @override
  Future<String?> token() async {
    requests++;
    return value;
  }

  @override
  Stream<String> get onTokenRefresh => refresh.stream;

  Future<void> close() => refresh.close();
}

class _Repository extends FakeNotificationRepository {
  final registered = <String>[];
  final unregistered = <String>[];
  Object? unregisterError;

  @override
  Future<void> registerDeviceToken(String token, String platform) async =>
      registered.add(token);

  @override
  Future<void> unregisterDeviceToken(String token) async {
    unregistered.add(token);
    final error = unregisterError;
    if (error != null) {
      throw error;
    }
  }
}

void main() {
  late _Repository repository;
  late _Tokens tokens;
  late FcmPushService push;

  setUp(() {
    repository = _Repository();
    tokens = _Tokens();
    push = FcmPushService(repository, _config, tokens);
  });

  tearDown(() => tokens.close());

  test(
    'Success: stop unregisters the token and start registers again',
    () async {
      await push.start();
      await push.stop();
      await push.start();

      expect(repository.registered, ['fcm-1', 'fcm-1']);
      expect(repository.unregistered, ['fcm-1']);
      expect(tokens.requests, 2);
    },
  );

  test(
    'Failure: an offline unregister never throws and still resets',
    () async {
      repository.unregisterError = const NetworkFailure('offline');
      await push.start();

      await expectLater(push.stop(), completes);
      await push.start();

      expect(tokens.requests, 2);
    },
  );

  test(
    'Security: after stop a token refresh is no longer registered',
    () async {
      await push.start();
      await push.stop();

      tokens.refresh.add('fcm-2');
      await Future<void>.delayed(Duration.zero);

      expect(repository.registered, ['fcm-1']);
    },
  );

  test('Success: start is idempotent while started; stop without a token is '
      'a no-op', () async {
    await push.stop();
    await push.start();
    await push.start();

    expect(tokens.requests, 1);
    expect(repository.unregistered, isEmpty);
  });

  test('Failure: a denied permission registers nothing', () async {
    tokens.value = null;

    await push.start();
    await push.stop();

    expect(repository.registered, isEmpty);
    expect(repository.unregistered, isEmpty);
  });
}
