import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/outbox_scheduler.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';

final _now = DateTime.utc(2026, 1, 1, 12);

PendingMutation _due(Duration offset) => PendingMutation(
  entityType: MutationEntity.vehicle,
  operation: MutationOperation.update,
  entityId: 1,
  payloadJson: '{}',
  enqueuedAt: DateTime.utc(2026),
  nextAttemptAt: _now.add(offset),
);

void main() {
  late OutboxScheduler scheduler;

  setUp(() => scheduler = OutboxScheduler(() => _now));

  test('Success: a completed drain waits for the earliest future due date', () {
    final delay = scheduler.nextDelay(DrainOutcome.completed, [
      _due(const Duration(seconds: 8)),
      _due(const Duration(seconds: 2)),
    ]);

    expect(delay, const Duration(seconds: 2));
  });

  test('Success: nothing backing off arms no timer', () {
    expect(scheduler.nextDelay(DrainOutcome.completed, const []), isNull);
  });

  test(
    'Failure: an overdue entry never yields a zero/negative delay (hot loop)',
    () {
      final overdue = [_due(const Duration(minutes: -3))];

      expect(scheduler.nextDelay(DrainOutcome.completed, overdue), isNull);
      expect(
        scheduler.nextDelay(DrainOutcome.networkStall, overdue),
        const Duration(seconds: 15),
      );
    },
  );

  test('Failure: consecutive network stalls grow 15s → 30s → 60s → 60s', () {
    final delays = [
      for (var i = 0; i < 4; i++)
        scheduler.nextDelay(DrainOutcome.networkStall, const []),
    ];

    expect(delays, const [
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(seconds: 60),
      Duration(seconds: 60),
    ]);
  });

  test('Success: a completed drain resets the stall backoff', () {
    scheduler
      ..nextDelay(DrainOutcome.networkStall, const [])
      ..nextDelay(DrainOutcome.completed, const []);

    expect(
      scheduler.nextDelay(DrainOutcome.networkStall, const []),
      const Duration(seconds: 15),
    );
  });

  test('Security: a 401 arms no timer, even with entries backing off', () {
    final delay = scheduler.nextDelay(DrainOutcome.unauthenticated, [
      _due(const Duration(seconds: 2)),
    ]);

    expect(delay, isNull);
  });
}
