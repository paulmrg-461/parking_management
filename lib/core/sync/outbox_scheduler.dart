import 'dart:math';

import 'pending_mutation.dart';

/// How a drain of the outbox ended.
enum DrainOutcome {
  /// Every eligible entry was attempted (some may be backing off).
  completed,

  /// A [NetworkFailure] stopped the drain: the link is flaky.
  networkStall,

  /// An [AuthenticationFailure] stopped the drain: only a login helps.
  unauthenticated,
}

/// Pure retry-timer policy for `SyncService` (no I/O, injectable clock).
///
/// - [DrainOutcome.networkStall] → [stallBackoffFor] (15s → 30s → 60s),
///   ignoring due dates: a due entry would only hit the same dead link, and
///   an overdue one must never turn into a zero delay (hot retry loop).
/// - [DrainOutcome.unauthenticated] → no timer; the next login flushes.
/// - [DrainOutcome.completed] → the earliest FUTURE `nextAttemptAt`, or no
///   timer when nothing is backing off. Overdue dates are ignored: an entry
///   that is due but was not attempted is waiting on an earlier entry of
///   its aggregate, which carries its own due date. So are dates beyond
///   [maxBackoff], which only a wrong device clock can write.
class OutboxScheduler {
  OutboxScheduler([DateTime Function()? clock])
    : _clock = clock ?? DateTime.now;

  static const stallBase = Duration(seconds: 15);
  static const maxStallBackoff = Duration(seconds: 60);
  static const maxBackoff = Duration(minutes: 5);

  final DateTime Function() _clock;
  int _stalls = 0;

  /// [stallBase] doubled per consecutive network stall, capped at
  /// [maxStallBackoff].
  static Duration stallBackoffFor(int stalls) {
    final seconds = stallBase.inSeconds * pow(2, min(stalls, 8)).toInt();
    return Duration(seconds: min(seconds, maxStallBackoff.inSeconds));
  }

  /// Delay before the next automatic drain, `null` for "do not arm a timer".
  Duration? nextDelay(DrainOutcome outcome, Iterable<PendingMutation> pending) {
    if (outcome == DrainOutcome.networkStall) {
      return stallBackoffFor(_stalls++);
    }
    _stalls = 0;
    if (outcome == DrainOutcome.unauthenticated) {
      return null;
    }
    return _untilEarliestFutureDue(pending);
  }

  Duration? _untilEarliestFutureDue(Iterable<PendingMutation> pending) {
    final now = _clock();
    Duration? shortest;
    for (final mutation in pending) {
      final wait = mutation.nextAttemptAt?.difference(now);
      if (wait != null && wait > Duration.zero && wait <= maxBackoff) {
        shortest = shortest == null || wait < shortest ? wait : shortest;
      }
    }
    return shortest;
  }
}
