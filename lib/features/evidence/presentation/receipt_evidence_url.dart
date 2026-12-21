import '../../../core/receipt/evidence_link.dart';
import '../application/evidence_link_resolver.dart';

/// Evidence URL for a receipt: token link when a resolver is supplied, legacy
/// otherwise (tests, early boot).
Future<String?> receiptEvidenceUrl(
  int sessionId, {
  EvidenceLinkResolver? resolver,
}) {
  if (resolver == null) {
    return Future.value(publicEvidenceUrl(sessionId));
  }
  return resolver.urlFor(sessionId);
}
