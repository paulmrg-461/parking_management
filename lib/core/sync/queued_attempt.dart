import 'dart:async';

import 'pending_mutation.dart';
import 'sync_outbox.dart';

/// What makes two confirmations the same write: the [entity] row and its
/// [business] payload fields (a null value also matches an absent field).
class QueuedAttemptQuery {
  const QueuedAttemptQuery({
    required this.entity,
    required this.business,
    this.entityId,
    this.maxAge,
  });

  final MutationEntity entity;
  final int? entityId;
  final Map<String, Object?> business;

  /// Older entries are another write with the same data (a new visit).
  final Duration? maxAge;

  bool matches(PendingMutation mutation) {
    if (mutation.entityType != entity || mutation.entityId != entityId) {
      return false;
    }
    final limit = maxAge;
    if (limit != null &&
        DateTime.now().difference(mutation.enqueuedAt) > limit) {
      return false;
    }
    final payload = mutation.decodePayload();
    return business.entries.every((e) => payload[e.key] == e.value);
  }
}

extension QueuedAttempts on SyncOutbox {
  static const _readLimit = Duration(seconds: 2);

  /// `client_ref` of the pending entry for the same write, so sending it again
  /// never uses another key. Best effort: a slow or broken local store must
  /// not block an online write.
  Future<String?> queuedRefOf(QueuedAttemptQuery query) async {
    try {
      for (final entry in await listPending().timeout(_readLimit)) {
        if (query.matches(entry.value)) {
          return entry.value.decodePayload()['client_ref'] as String?;
        }
      }
    } on Object {
      // Unknown queue: the attempt keeps its own key.
    }
    return null;
  }
}
