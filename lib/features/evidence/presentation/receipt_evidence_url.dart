import '../../../app/di/injection.dart';
import '../../../core/receipt/evidence_link.dart';
import '../application/evidence_link_resolver.dart';

/// Evidence URL for a receipt: token link when reachable, legacy otherwise.
/// Without the resolver (tests, early boot) it is the legacy link.
Future<String?> receiptEvidenceUrl(int sessionId) {
  if (!serviceLocator.isRegistered<EvidenceLinkResolver>()) {
    return Future.value(publicEvidenceUrl(sessionId));
  }
  return serviceLocator<EvidenceLinkResolver>().urlFor(sessionId);
}
