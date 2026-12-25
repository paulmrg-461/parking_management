import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:parking_management/core/storage/hive_encryption.dart';
import 'package:parking_management/core/storage/hive_key_value_store.dart';
import 'package:parking_management/core/storage/stored_boxes.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/sync_outbox.dart';

class _Keys implements HiveKeyProvider {
  _Keys(this.bytes);

  List<int>? bytes;

  @override
  Future<List<int>> key() async =>
      bytes ?? (throw const HiveKeyUnavailable('keystore locked'));
}

PendingMutation _checkOut(int session) => PendingMutation(
  entityType: MutationEntity.checkOut,
  operation: MutationOperation.close,
  entityId: session,
  payloadJson: '{"client_ref":"ref-$session"}',
  enqueuedAt: DateTime.utc(2026),
);

/// A phone restored from a backup, or one whose keystore was reset: the files
/// are there and the key that wrote them is not.
void main() {
  late Directory dir;
  final oldKey = Hive.generateSecureKey();
  final newKey = Hive.generateSecureKey();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('unreadable_storage');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    resetHiveVault();
    await dir.delete(recursive: true);
  });

  Future<void> restartWith(List<int>? key, {List<String>? reported}) async {
    await Hive.close();
    final vault = HiveVault(_Keys(key), rebuildable: rebuildableBoxes);
    if (reported != null) {
      vault.reportTo((error) => reported.add(error.box));
    }
    configureHiveVault(vault);
  }

  HiveKeyValueStore store() =>
      HiveKeyValueStore(pathProvider: () async => dir.path);

  test('Failure: a lost key does not stop the app from starting', () async {
    await restartWith(oldKey);
    await store().init();
    await store().put('preferences', 'theme', 'dark');
    final reported = <String>[];
    await restartWith(newKey, reported: reported);

    final restarted = store();
    await restarted.init();

    expect(restarted.get('preferences', 'theme'), isNull);
    await restarted.put('preferences', 'theme', 'light');
    expect(restarted.get('preferences', 'theme'), 'light');
    expect(reported, ['preferences']);
  });

  test('Failure: a locked keystore starts empty and deletes nothing', () async {
    await restartWith(oldKey);
    await store().init();
    await store().put('preferences', 'theme', 'dark');
    await restartWith(null);

    final locked = store();
    await locked.init();
    expect(locked.get('preferences', 'theme'), isNull);

    await restartWith(oldKey);
    final unlocked = store();
    await unlocked.init();
    expect(unlocked.get('preferences', 'theme'), 'dark');
  });

  test('Failure: work can still be queued over an unreadable queue', () async {
    await restartWith(oldKey);
    await HiveSyncOutbox().enqueue(_checkOut(1));
    final reported = <String>[];
    await restartWith(newKey, reported: reported);

    final outbox = HiveSyncOutbox();
    await outbox.enqueue(_checkOut(2));

    expect((await outbox.listPending()).single.value.entityId, 2);
    expect(reported, contains('sync_outbox'));
  });

  test('Security: both queues are sent when the key is back', () async {
    await restartWith(oldKey);
    await HiveSyncOutbox().enqueue(_checkOut(1));
    await restartWith(null);
    await HiveSyncOutbox().enqueue(_checkOut(2));
    await restartWith(oldKey);

    final outbox = HiveSyncOutbox();
    final ids = (await outbox.listPending()).map((e) => e.value.entityId);

    expect(ids, [1, 2]);
    await restartWith(oldKey);
    expect(await HiveSyncOutbox().listPending(), hasLength(2));
  });

  test('Success: the badge keeps listening when a write fails', () async {
    await restartWith(oldKey);
    final outbox = HiveSyncOutbox();
    var changes = 0;
    final listening = outbox.watch().listen((_) => changes++);
    await outbox.enqueue(_checkOut(1));
    // A failed append closes the box, so that the torn record is cut off.
    await Hive.box<String>('sync_outbox').close();

    await outbox.enqueue(_checkOut(2));
    await Future<void>.delayed(Duration.zero);

    expect(changes, 2);
    await listening.cancel();
  });
}
