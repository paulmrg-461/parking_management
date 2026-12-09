import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/user_scoped_sync_outbox.dart';

import '../../helpers/fake_sync_outbox.dart';

PendingMutation _mutation(int id, {String? owner, bool dead = false}) =>
    PendingMutation(
      entityType: MutationEntity.vehicle,
      operation: MutationOperation.update,
      entityId: id,
      payloadJson: '{}',
      enqueuedAt: DateTime.utc(2026),
      deadLettered: dead,
      userKey: owner,
    );

void main() {
  late FakeSyncOutbox inner;
  String? current;
  late UserScopedSyncOutbox outbox;

  setUp(() {
    inner = FakeSyncOutbox();
    current = 'ana';
    outbox = UserScopedSyncOutbox(inner, () async => current);
  });

  test('Success: enqueue stamps the signed-in user (normalized)', () async {
    current = '  Ana ';

    await outbox.enqueue(_mutation(1));

    expect(inner.all.single.userKey, 'ana');
    expect((await outbox.listPending()).single.value.entityId, 1);
  });

  test(
    'Security: another user never sees, nor replays, my pending entries',
    () async {
      await outbox.enqueue(_mutation(1));

      current = 'beto';

      expect(await outbox.listPending(), isEmpty);
      expect((await outbox.snapshot()).pending, isEmpty);
      expect(inner.all, hasLength(1), reason: 'kept for when ana signs in');
    },
  );

  test('Security: signed out, nothing is replayable', () async {
    await outbox.enqueue(_mutation(1));
    current = null;

    expect(await outbox.listPending(), isEmpty);
  });

  test(
    'Success: legacy entries without an owner replay for whoever signs in',
    () async {
      await inner.enqueue(_mutation(1));
      current = 'beto';

      expect((await outbox.snapshot()).pending.single.value.userKey, isNull);
    },
  );

  test('Failure: dead letters stay visible to the operator on duty', () async {
    await inner.enqueue(_mutation(1, owner: 'ana', dead: true));
    current = 'beto';

    expect((await outbox.snapshot()).deadLetters, hasLength(1));
    expect(await outbox.listDeadLetters(), hasLength(1));
  });

  test('Success: an explicit owner is never overwritten', () async {
    await outbox.enqueue(_mutation(1, owner: 'ana'));
    current = 'beto';

    await outbox.enqueue(_mutation(2, owner: 'ana'));

    expect(inner.all.map((m) => m.userKey), ['ana', 'ana']);
  });
}
