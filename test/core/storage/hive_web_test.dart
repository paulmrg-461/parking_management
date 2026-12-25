@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
// A second browser tab: its own memory over the same IndexedDB.
// ignore: implementation_imports
import 'package:hive_ce/src/hive_impl.dart';
import 'package:parking_management/core/storage/hive_encryption.dart';
import 'package:parking_management/core/storage/session_cache_cleaner.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/sync_outbox.dart';

/// Real IndexedDB, which the VM tests cannot see:
/// `flutter test --platform chrome test/core/storage/hive_web_test.dart`
class _Keys implements HiveKeyProvider {
  _Keys(this.bytes);

  final List<int> bytes;

  @override
  Future<List<int>> key() async => bytes;
}

PendingMutation _checkOut(int session) => PendingMutation(
  entityType: MutationEntity.checkOut,
  operation: MutationOperation.close,
  entityId: session,
  payloadJson: '{"client_ref":"ref-$session"}',
  enqueuedAt: DateTime.utc(2026),
);

void main() {
  const limit = Duration(seconds: 5);

  tearDown(() async {
    await Hive.close();
    resetHiveVault();
  });

  test('Success: an encrypted box opens again, always', () async {
    // One start in twenty failed: 200 rounds cannot pass by luck.
    for (var i = 0; i < 200; i++) {
      final vault = HiveVault(_Keys(Hive.generateSecureKey()));
      final box = await vault.open<Object?>('web_$i');
      await box.put('theme', 'dark');
      await box.close();

      final again = await vault.open<Object?>('web_$i').timeout(limit);

      expect(again.get('theme'), 'dark', reason: 'round $i');
      await again.close();
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Success: a plain box keeps its entries and gets encrypted', () async {
    final plain = await Hive.openBox<Object?>('web_plain');
    await plain.putAll({'theme': 'dark', 'minutes': 15});
    await plain.close();
    final vault = HiveVault(_Keys(Hive.generateSecureKey()));

    final box = await vault.open<Object?>('web_plain').timeout(limit);

    expect(box.toMap(), {'theme': 'dark', 'minutes': 15});
    await box.close();
    final reopened = await vault.open<Object?>('web_plain').timeout(limit);
    expect(reopened.get('minutes'), 15);
  });

  test('Security: a wrong key keeps the queue on disk', () async {
    final right = HiveVault(_Keys(Hive.generateSecureKey()));
    final box = await right.open<String>('web_queue');
    await box.put(0, 'charge');
    await box.close();

    await expectLater(
      HiveVault(_Keys(Hive.generateSecureKey()))
          .open<String>('web_queue')
          .timeout(limit),
      throwsA(isA<HiveEncryptionError>()),
    );

    final reopened = await right.open<String>('web_queue').timeout(limit);
    expect(reopened.get(0), 'charge');
  });

  test('Security: a sign-out ends while another tab is open', () async {
    configureHiveVault(HiveVault(_Keys(Hive.generateSecureKey())));
    await (await openEncryptedBox<String>('vehicles')).put('k', 'plate');
    await Hive.box<String>('vehicles').close();
    await openEncryptedBox<String>('vehicles');
    final tab = HiveImpl();
    await tab.openLazyBox<Object?>('tariffs');
    addTearDown(tab.close);

    await const SessionCacheCleaner().clear().timeout(limit);

    expect(await openEncryptedBox<String>('vehicles'), isEmpty);
  });

  test(
    'Security: a write in another tab never replaces a queued one',
    () async {
      final outbox = HiveSyncOutbox();
      expect(await outbox.listPending(), isEmpty);
      final tab = HiveImpl();
      final other = await tab.openBox<String>('sync_outbox');
      await other.add('from the other tab');

      await outbox.enqueue(_checkOut(1));
      await tab.close();
      await Hive.close();

      expect(await Hive.openBox<String>('sync_outbox'), hasLength(2));
    },
  );
}
