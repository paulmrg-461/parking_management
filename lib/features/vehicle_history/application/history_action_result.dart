import '../../../core/error/failure.dart';

/// Outcome of a side action (WhatsApp queue, fiscal issuance) launched from
/// the vehicle history: success, a localized failure, or the feature is not
/// configured on this site.
sealed class HistoryActionResult<T> {
  const HistoryActionResult();
}

class HistoryResultOk<T> extends HistoryActionResult<T> {
  const HistoryResultOk(this.value);

  final T value;
}

class HistoryResultFailure<T> extends HistoryActionResult<T> {
  const HistoryResultFailure(this.failure);

  final Failure failure;
}

class HistoryResultUnavailable<T> extends HistoryActionResult<T> {
  const HistoryResultUnavailable();
}
