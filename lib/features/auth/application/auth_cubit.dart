import 'dart:async';
import 'dart:developer' as developer;

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../domain/entities/auth_session.dart';
import '../domain/entities/pin_check.dart';
import '../domain/repositories/auth_repository.dart';
import '../../../core/state/resilient_cubit.dart';
import 'auth_hooks.dart';

export 'auth_hooks.dart';

sealed class AuthState extends Equatable {
  const AuthState();

  @override
  List<Object?> get props => const [];
}

class AuthInitial extends AuthState {
  const AuthInitial();
}

class AuthLoading extends AuthState {
  const AuthLoading();
}

class AuthAuthenticated extends AuthState {
  const AuthAuthenticated(this.session);

  final AuthSession session;

  @override
  List<Object?> get props => [session];
}

class AuthUnauthenticated extends AuthState {
  const AuthUnauthenticated({this.expired = false});

  /// True when the backend rejected a request with 401 (not a user logout).
  final bool expired;

  @override
  List<Object?> get props => [expired];
}

class AuthFailure extends AuthState {
  const AuthFailure(this.message, {this.failure});

  AuthFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

class AuthCubit extends ResilientCubit<AuthState> {
  AuthCubit(this._repository, [this._hooks = const AuthHooks()])
    : super(const AuthInitial());

  /// Upper bound per sign-out hook: an offline device must not hang on a
  /// push unregister before reaching the login screen.
  static const signingOutTimeout = Duration(seconds: 5);

  final AuthRepository _repository;
  final AuthHooks _hooks;

  Future<void> restore() async {
    emit(const AuthLoading());
    try {
      final session = await _repository.restoreSession();
      if (session == null) {
        emit(const AuthUnauthenticated());
        return;
      }
      await _signedIn(session);
    } on Object catch (error, stack) {
      reportUnexpected(error, stack);
      // Corrupt local storage must never leave the app on the splash forever.
      emit(const AuthUnauthenticated());
    }
  }

  Future<void> login(String username, String pin) async {
    emit(const AuthLoading());
    try {
      await _signedIn(await _repository.login(username, pin));
    } on Failure catch (failure) {
      emit(AuthFailure.of(failure));
    } on Exception catch (error, stack) {
      reportUnexpected(error, stack);
      emit(const AuthFailure('Login failed'));
    }
  }

  /// Lot first (the first request needs `x-lot-id`), then the session is
  /// exposed, then the follow-up work runs in the background: the queue may
  /// have been waiting on a 401, push needs a token, branding is per lot.
  Future<void> _signedIn(AuthSession session) async {
    await _sessionReady();
    emit(AuthAuthenticated(session));
    unawaited(_runAll(_hooks.signedIn));
  }

  /// A broken lot lookup must not block sign-in: requests then fail closed
  /// with `LotRequiredError` until the next refresh.
  Future<void> _sessionReady() async {
    try {
      await _hooks.sessionReady?.call();
    } on Object catch (error, stack) {
      _log('session ready', (error, stack));
    }
  }

  /// Checks the PIN of the signed-in user for the lock screen WITHOUT
  /// emitting: the router must not see a loading/failed session and leave
  /// the current page.
  Future<PinCheck> verifyPin(String pin) async {
    final current = state;
    if (current is! AuthAuthenticated) {
      return PinCheck.invalid;
    }
    try {
      return await _repository.verifyPin(current.session.user.username, pin);
    } on Failure catch (failure) {
      return PinCheck.unavailable(failure);
    }
  }

  /// Queued offline changes of the signed-in user that have not synced yet;
  /// the UI warns before a sign-out strands them until this user returns.
  Future<int> pendingSyncCount() async {
    try {
      return await _hooks.pendingWork?.call() ?? 0;
    } on Object catch (error, stack) {
      reportUnexpected(error, stack);
      return 0;
    }
  }

  /// Always ends signed out, even offline or when a step throws.
  Future<void> logout() => _signOut(const AuthUnauthenticated());

  /// Called by the network layer on a 401 for an authenticated request.
  /// Ignored unless a user is signed in (avoids loops on the login screen).
  Future<void> sessionExpired() async {
    if (state is! AuthAuthenticated) {
      return;
    }
    await _signOut(const AuthUnauthenticated(expired: true));
  }

  Future<void> _signOut(AuthUnauthenticated next) async {
    try {
      await _runAll(_hooks.signingOut, timeout: signingOutTimeout);
      await _repository.logout();
    } on Object catch (error, stack) {
      _log('logout', (error, stack));
    } finally {
      emit(next);
    }
  }

  /// Runs every hook in order; one failing (or timing out) never skips the
  /// next one.
  static Future<void> _runAll(
    Map<String, AuthHook> hooks, {
    Duration? timeout,
  }) async {
    for (final MapEntry(key: name, value: hook) in hooks.entries) {
      try {
        final run = hook();
        await (timeout == null ? run : run.timeout(timeout));
      } on Object catch (error, stack) {
        _log(name, (error, stack));
      }
    }
  }

  static void _log(String step, (Object, StackTrace) failure) {
    final (error, stack) = failure;
    developer.log(
      'auth hook "$step" failed',
      name: 'auth',
      error: error,
      stackTrace: stack,
    );
  }
}
