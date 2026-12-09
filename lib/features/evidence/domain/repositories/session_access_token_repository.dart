/// Per-session access token printed in the receipt QR (staff only).
abstract class SessionAccessTokenRepository {
  /// Throws a `Failure` when the session is not of the current lot or the
  /// server is unreachable.
  Future<String> tokenFor(int sessionId);
}
