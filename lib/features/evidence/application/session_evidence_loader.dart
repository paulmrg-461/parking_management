import '../domain/entities/session_evidence.dart';
import '../domain/repositories/session_evidence_repository.dart';

/// Loads the evidence gallery of one session for the in-app sheet. The
/// repository is lot-scoped by RLS and the URLs are short-lived.
class SessionEvidenceLoader {
  SessionEvidenceLoader(this._repository);

  final SessionEvidenceRepository _repository;

  Future<List<SessionEvidence>> listForSession(int sessionId) =>
      _repository.listForSession(sessionId);
}
