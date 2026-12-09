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

  test('Security: legacy entries become dead letters, never pending', () async {
    await inner.enqueue(_mutation(1));
    current = 'beto';

    final snap = await outbox.snapshot();

    expect(snap.pending, isEmpty);
    final dead = snap.deadLetters.single.value;
    expect(dead.lastError, PendingMutation.legacyOwnerUnknown);
    expect(dead.userKey, isNull);
    expect(await outbox.listPending(), isEmpty);
  });

  test(
    'Success: retrying a legacy dead letter stamps the current user',
    () async {
      await inner.enqueue(_mutation(1));
      current = 'beto';
      final key = (await outbox.listDeadLetters()).single.key;

      await outbox.replace(
        key,
        (await outbox.listDeadLetters()).single.value.retried(),
      );

      final pending = (await outbox.listPending()).single.value;
      expect(pending.userKey, 'beto');
      expect(pending.deadLettered, isFalse);
      expect(pending.lastError, isNull);
    },
  );

  test('Success: new entries are unaffected by the quarantine', () async {
    await outbox.enqueue(_mutation(1));
    await inner.enqueue(_mutation(2));

    final snap = await outbox.snapshot();

    expect(snap.pending.single.value.entityId, 1);
    expect(snap.deadLetters.single.value.entityId, 2);
  });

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
