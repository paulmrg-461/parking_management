import '../../../core/receipt/feedback_link.dart';
import '../application/feedback_link_resolver.dart';

/// Survey URL for a receipt: token link when a resolver is supplied, legacy
/// otherwise (tests, early boot).
Future<String?> receiptFeedbackUrl(
  int sessionId, {
  required String plate,
  FeedbackLinkResolver? resolver,
}) {
  if (resolver == null) {
    return Future.value(publicFeedbackUrl(sessionId, plate: plate));
  }
  return resolver.urlFor(sessionId, plate: plate);
}
