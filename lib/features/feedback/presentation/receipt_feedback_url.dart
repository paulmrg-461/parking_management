import '../../../app/di/injection.dart';
import '../../../core/receipt/feedback_link.dart';
import '../application/feedback_link_resolver.dart';

/// Survey URL for a receipt: token link when reachable, legacy otherwise.
/// Without the resolver (tests, early boot) it is the legacy link.
Future<String?> receiptFeedbackUrl(int sessionId, {required String plate}) {
  if (!serviceLocator.isRegistered<FeedbackLinkResolver>()) {
    return Future.value(publicFeedbackUrl(sessionId, plate: plate));
  }
  return serviceLocator<FeedbackLinkResolver>().urlFor(sessionId, plate: plate);
}
