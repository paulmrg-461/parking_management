import '../../../core/receipt/evidence_link.dart';
import '../domain/repositories/session_access_token_repository.dart';

/// Builds the receipt's evidence URL. Prefers the unguessable token link; when
/// the token cannot be fetched (offline, no permission) it falls back to the
/// legacy session link so the receipt still prints.
class EvidenceLinkResolver {
  EvidenceLinkResolver(this._tokens, [this._base]);

  final SessionAccessTokenRepository _tokens;
  final String? _base;

  Future<String?> urlFor(int sessionId) async {
    final legacy = publicEvidenceUrl(sessionId, base: _base);
    if (legacy == null) {
      return null;
    }
    try {
      final token = await _tokens.tokenFor(sessionId);
      return publicEvidenceUrl(sessionId, base: _base, token: token);
    } on Object {
      // Failures are not Exceptions: any error means "keep the legacy link".
      return legacy;
    }
  }
}
