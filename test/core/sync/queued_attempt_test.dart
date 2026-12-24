import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/queued_attempt.dart';
import 'package:parking_management/core/sync/sync_outbox.dart';

import '../../helpers/fake_sync_outbox.dart';

class _BrokenOutbox extends FakeSyncOutbox {
  @override
  Future<List<OutboxEntry>> listPending() => throw StateError('corrupt');
}

PendingMutation _entry({
  int entityId = 1,
  bool deadLettered = false,
  Duration age = Duration.zero,
}) => PendingMutation(
  entityType: MutationEntity.checkOut,
  operation: MutationOperation.close,
  entityId: entityId,
  payloadJson: '{"client_ref":"ref-$entityId","method":"cash"}',
  enqueuedAt: DateTime.now().subtract(age),
  deadLettered: deadLettered,
);

const _query = QueuedAttemptQuery(
  entity: MutationEntity.checkOut,
  entityId: 1,
  business: {'method': 'cash', 'card_type': null},
  maxAge: Duration(minutes: 10),
);

void main() {
  test('Success: finds the key of the same write', () async {
    final outbox = FakeSyncOutbox();
    await outbox.enqueue(_entry(entityId: 2));
    await outbox.enqueue(_entry());

    expect(await outbox.queuedRefOf(_query), 'ref-1');
  });

  test('Failure: a broken queue does not block the write', () async {
    expect(await _BrokenOutbox().queuedRefOf(_query), isNull);
  });

  test('Security: other rows, old or rejected entries lend no key', () async {
    final outbox = FakeSyncOutbox();
    await outbox.enqueue(_entry(entityId: 2));
    await outbox.enqueue(_entry(deadLettered: true));
    await outbox.enqueue(_entry(age: const Duration(minutes: 11)));

    expect(await outbox.queuedRefOf(_query), isNull);
  });

  test('Security: a changed payload is another write', () async {
    final outbox = FakeSyncOutbox();
    await outbox.enqueue(_entry());

    const card = QueuedAttemptQuery(
      entity: MutationEntity.checkOut,
      entityId: 1,
      business: {'method': 'card'},
    );
    expect(await outbox.queuedRefOf(card), isNull);
  });
}
