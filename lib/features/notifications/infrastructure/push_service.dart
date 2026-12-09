import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/config/app_config.dart';
import '../domain/repositories/notification_repository.dart';

/// Registers this device for background push. In-app notifications do not
/// depend on it: they arrive through Realtime even when FCM is disabled.
///
/// Lifecycle: [start] after every sign-in (login AND cold-start restore),
/// [stop] before every sign-out, while the token still authorizes the
/// unregister call; a device must not keep receiving the previous user's
/// pushes.
abstract class PushService {
  Future<void> start();

  Future<void> stop();
}

class NoopPushService implements PushService {
  const NoopPushService();

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}
}

/// The Firebase side of [FcmPushService] (seam for tests).
abstract class PushTokenSource {
  /// Initializes Firebase and asks for permission; `null` token when the user
  /// denied it.
  Future<String?> token();

  Stream<String> get onTokenRefresh;
}

class FirebasePushTokenSource implements PushTokenSource {
  FirebasePushTokenSource(this._config);

  final AppConfig _config;

  @override
  Future<String?> token() async {
    await _initialize();
    final settings = await FirebaseMessaging.instance.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      return null;
    }
    return FirebaseMessaging.instance.getToken(
      vapidKey: _config.fcmVapidKey.isEmpty ? null : _config.fcmVapidKey,
    );
  }

  @override
  Stream<String> get onTokenRefresh =>
      FirebaseMessaging.instance.onTokenRefresh;

  Future<void> _initialize() async {
    if (Firebase.apps.isNotEmpty) {
      return;
    }
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: _config.firebaseApiKey,
        appId: _config.firebaseAppId,
        messagingSenderId: _config.firebaseMessagingSenderId,
        projectId: _config.firebaseProjectId,
        storageBucket: _config.firebaseStorageBucket.isEmpty
            ? null
            : _config.firebaseStorageBucket,
      ),
    );
  }
}

class FcmPushService implements PushService {
  FcmPushService(this._repository, this._config, [PushTokenSource? tokens])
    : _tokens = tokens ?? FirebasePushTokenSource(_config);

  final NotificationRepository _repository;
  final AppConfig _config;
  final PushTokenSource _tokens;
  bool _started = false;
  String? _token;
  StreamSubscription<String>? _refresh;

  @override
  Future<void> start() async {
    if (_started || !_config.fcmEnabled || !_hasFirebaseOptions) {
      return;
    }
    _started = true;
    try {
      final token = await _tokens.token();
      if (token == null) {
        return;
      }
      await _register(token);
      _refresh = _tokens.onTokenRefresh.listen(_register);
    } catch (error, stack) {
      // A missing/invalid Firebase project must never block login.
      developer.log('push start failed', error: error, stackTrace: stack);
      _started = false;
    }
  }

  /// Unregisters the current token (best effort) and resets, so the next
  /// sign-in registers again for the new user.
  @override
  Future<void> stop() async {
    final token = _token;
    await _refresh?.cancel();
    _refresh = null;
    _token = null;
    _started = false;
    if (token == null) {
      return;
    }
    try {
      await _repository.unregisterDeviceToken(token);
    } on Object catch (error, stack) {
      // Offline sign-out: the server prunes tokens FCM reports as stale.
      developer.log('push unregister failed', error: error, stackTrace: stack);
    }
  }

  bool get _hasFirebaseOptions =>
      _config.firebaseApiKey.isNotEmpty &&
      _config.firebaseAppId.isNotEmpty &&
      _config.firebaseMessagingSenderId.isNotEmpty &&
      _config.firebaseProjectId.isNotEmpty;

  Future<void> _register(String? token) async {
    if (token == null || token.isEmpty) {
      return;
    }
    _token = token;
    try {
      await _repository.registerDeviceToken(token, _platform);
    } on Object {
      // The token is refreshed by FCM; retry on the next event.
    }
  }

  String get _platform {
    if (kIsWeb) {
      return 'web';
    }
    return defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  }
}
