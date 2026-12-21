import '../error/failure.dart';

/// Result of a one-shot side action (queue a message, issue a document):
/// success with a value, a localized failure, or the feature is unavailable
/// on this site.
sealed class ActionResult<T> {
  const ActionResult();
}

final class ActionOk<T> extends ActionResult<T> {
  const ActionOk(this.value);

  final T value;
}

final class ActionFailed<T> extends ActionResult<T> {
  const ActionFailed(this.failure);

  final Failure failure;
}

final class ActionUnavailable<T> extends ActionResult<T> {
  const ActionUnavailable();
}
