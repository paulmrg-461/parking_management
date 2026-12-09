import 'dart:developer' as developer;

import '../../../core/error/failure.dart';
import '../../../core/storage/session_cache_cleaner.dart';
import '../domain/entities/auth_session.dart';
import '../domain/entities/pin_check.dart';
import '../domain/repositories/auth_repository.dart';
import 'auth_local_data_source.dart';
import 'auth_remote_data_source.dart';
import 'local_pin_verifier.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(
    this._remote,
    this._local, {
    this._caches,
    this._signOut,
    this._pins,
  });

  final AuthRemoteDataSource _remote;
  final AuthLocalDataSource _local;
  final SessionCacheCleaner? _caches;
  final Future<void> Function()? _signOut;
  final LocalPinVerifier? _pins;

  @override
  Future<AuthSession> login(String username, String pin) async {
    final session = await _remote.login(username, pin);
    await _local.saveSession(session);
    await _rememberPin(username, pin);
    return session;
  }

  /// Every step runs even if an earlier one fails (offline, storage error):
  /// the device must end up signed out locally no matter what.
  @override
  Future<void> logout() async {
    // Local snapshot first: GoTrue's `signedOut` event then finds no session
    // and is not mistaken for an expiry.
    await _bestEffort('clear session', _local.clearSession);
    // The next user must not see the previous one's cached vehicles,
    // categories or tariffs.
    await _bestEffort('clear caches', () async => _caches?.clear());
    await _bestEffort('forget pin', () async => _pins?.forget());
    // Drop the SDK's own persisted session too; otherwise the next cold
    // start would auto-restore it while the app shows the login screen.
    await _bestEffort('sign out', () async => _signOut?.call());
  }

  @override
  Future<AuthSession?> restoreSession() => _local.readSession();

  @override
  Future<PinCheck> verifyPin(String username, String pin) async {
    try {
      await login(username, pin);
      return PinCheck.valid;
    } on AuthenticationFailure {
      return PinCheck.invalid;
    } on NetworkFailure catch (failure) {
      // Offline, 5xx or rate limited (all NetworkFailure): fall back to the
      // verifier stored at the last login.
      return _verifyOffline((username, pin), failure);
    } on Exception {
      // A raw transport error (socket, TLS) never proves the PIN wrong.
      return _verifyOffline((username, pin), const NetworkFailure());
    }
  }

  Future<PinCheck> _verifyOffline(
    (String, String) credentials,
    Failure failure,
  ) async {
    final (username, pin) = credentials;
    final matches = await _pins?.verify(username, pin);
    return switch (matches) {
      true => PinCheck.valid,
      false => PinCheck.invalid,
      null => PinCheck.unavailable(failure),
    };
  }

  /// A verifier that cannot be written only disables the offline unlock.
  Future<void> _rememberPin(String username, String pin) =>
      _bestEffort('remember pin', () async => _pins?.remember(username, pin));

  static Future<void> _bestEffort(
    String step,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on Object catch (error, stack) {
      developer.log(
        'auth: $step failed',
        name: 'auth',
        error: error,
        stackTrace: stack,
      );
    }
  }
}
