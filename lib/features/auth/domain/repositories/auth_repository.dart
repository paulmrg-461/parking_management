import '../entities/auth_session.dart';
import '../entities/pin_check.dart';

abstract class AuthRepository {
  Future<AuthSession> login(String username, String pin);

  /// Best effort: never throws, so a sign-out works offline.
  Future<void> logout();

  Future<AuthSession?> restoreSession();

  /// Re-checks [pin] for [username] without changing the app's auth state:
  /// online through the backend, offline against the local verifier stored
  /// at the last login.
  Future<PinCheck> verifyPin(String username, String pin);
}
