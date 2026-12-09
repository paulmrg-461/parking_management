import '../../../core/receipt/feedback_link.dart';
import '../../evidence/domain/repositories/session_access_token_repository.dart';

/// Builds the receipt's survey URL. Prefers the unguessable token link (the
/// same per-session token as the evidence link); when the token cannot be
/// fetched (offline, no permission) it falls back to the legacy session+plate
/// link so the receipt still prints.
class FeedbackLinkResolver {
  FeedbackLinkResolver(this._tokens, [this._base]);

  final SessionAccessTokenRepository _tokens;
  final String? _base;

  Future<String?> urlFor(int sessionId, {required String plate}) async {
    final legacy = publicFeedbackUrl(sessionId, plate: plate, base: _base);
    if (legacy == null) {
      return null;
    }
    try {
      final token = await _tokens.tokenFor(sessionId);
      return publicFeedbackUrl(
        sessionId,
        plate: plate,
        base: _base,
        token: token,
      );
    } on Object {
      // Failures are not Exceptions: any error means "keep the legacy link".
      return legacy;
    }
  }
}
