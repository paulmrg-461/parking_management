import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/auth/domain/entities/auth_session.dart';
import 'package:parking_management/features/auth/domain/entities/pin_check.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/auth/domain/repositories/auth_repository.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    this.sessionToRestore,
    this.loginError,
    this.gate,
    this.logoutError,
  });

  AuthSession? sessionToRestore;
  final Failure? loginError;

  /// When set, login waits for it (to observe the in-progress UI).
  final Future<void>? gate;
  int loginCalls = 0;

  /// Thrown by [logout] AFTER the local session is dropped (offline signOut).
  final Object? logoutError;
  final List<String> verifiedPins = [];

  @override
  Future<AuthSession> login(String username, String pin) async {
    loginCalls++;
    await gate;
    final error = loginError;
    if (error != null) {
      throw error;
    }
    return AuthSession(
      user: User(
        id: 1,
        username: username,
        displayName: 'Test User',
        role: UserRole.operator,
      ),
      token: 'token-1',
    );
  }

  @override
  Future<void> logout() async {
    sessionToRestore = null;
    final error = logoutError;
    if (error != null) {
      throw error;
    }
  }

  /// Mirrors [loginError]: a wrong PIN is invalid, a network failure is
  /// unavailable, anything else unlocks.
  @override
  Future<PinCheck> verifyPin(String username, String pin) async {
    verifiedPins.add(pin);
    await gate;
    return switch (loginError) {
      AuthenticationFailure() => PinCheck.invalid,
      final Failure failure => PinCheck.unavailable(failure),
      null => PinCheck.valid,
    };
  }

  @override
  Future<AuthSession?> restoreSession() async => sessionToRestore;
}
