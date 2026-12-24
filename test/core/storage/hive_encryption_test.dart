import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:parking_management/core/storage/hive_encryption.dart';

/// A key provider backed by memory; `null` means "this platform has no key".
class FakeKeyProvider implements HiveKeyProvider {
  FakeKeyProvider(this.keyBytes);

  List<int>? keyBytes;
  int calls = 0;

  @override
  Future<List<int>> key() async {
    calls++;
    final key = keyBytes;
    if (key == null) throw const HiveKeyUnavailable('insecure origin');
    return key;
  }
}

void main() {
  late Directory dir;

  setUpAll(() {
    // Hive needs a real path; the temp directory is per test file.
    dir = Directory.systemTemp.createTempSync('hive_encryption_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    try {
      dir.deleteSync(recursive: true);
    } on FileSystemException {
      // Best effort: the OS may still hold the file open.
    }
  });

  setUp(() async {
    await Hive.close();
    for (final name in ['prefs', 'outbox', 'broken']) {
      await Hive.deleteBoxFromDisk(name);
    }
  });

  test('Success: the key is generated once and reused', () async {
    final store = _FakeSecretStore();
    final provider = SecureStorageHiveKeyProvider(store);

    final first = await provider.key();
    final second = await provider.key();

    expect(first, hasLength(32));
    expect(second, first);
    expect(store.writeCalls, 1);
    expect(base64Decode(store.values['hive_key_v1']!), first);
  });

  test(
    'Security: a failing secret store surfaces the key as unavailable',
    () async {
      final provider = SecureStorageHiveKeyProvider(
        _FakeSecretStore(failReads: true),
      );

      await expectLater(provider.key(), throwsA(isA<HiveKeyUnavailable>()));
    },
  );

  test('Security: a provider without a key leaves a plain box', () async {
    final vault = HiveVault(FakeKeyProvider(null));

    final box = await vault.open<String>('prefs');
    await box.put('theme', 'dark');
    await box.close();

    // Plain file: a vault with a key now migrates it, keeping the entry.
    final encrypted = HiveVault(FakeKeyProvider(Hive.generateSecureKey()));
    final migrated = await encrypted.open<String>('prefs');
    expect(migrated.get('theme'), 'dark');
    await migrated.close();
  });

  test('Success: a plain box is migrated without losing data', () async {
    final plain = await Hive.openBox<String>('prefs');
    await plain.put('locale', 'es');
    await plain.put('theme', 'dark');
    await plain.close();

    final vault = HiveVault(FakeKeyProvider(Hive.generateSecureKey()));
    final box = await vault.open<String>('prefs');

    expect(box.get('locale'), 'es');
    expect(box.get('theme'), 'dark');
    await box.close();

    // A second run is a no-op: the box is already encrypted.
    final again = await vault.open<String>('prefs');
    expect(again.get('locale'), 'es');
    expect(again.length, 2);
    await again.close();
  });

  test('Success: outbox order and ids survive the migration', () async {
    final plain = await Hive.openBox<String>('outbox');
    for (final ref in ['ref-1', 'ref-2', 'ref-3']) {
      await plain.add(ref);
    }
    await plain.close();

    final vault = HiveVault(FakeKeyProvider(Hive.generateSecureKey()));
    final box = await vault.open<String>('outbox');

    expect(box.keys.toList(), [0, 1, 2]);
    expect(
      [for (final key in box.keys) box.get(key)],
      ['ref-1', 'ref-2', 'ref-3'],
    );
    await box.close();
  });

  test('Security: a wrong key fails closed and keeps the file', () async {
    final vault = HiveVault(FakeKeyProvider(Hive.generateSecureKey()));
    final box = await vault.open<String>('broken');
    await box.put('plate', 'ABC123');
    await box.close();

    final wrong = HiveVault(FakeKeyProvider(Hive.generateSecureKey()));
    await expectLater(
      wrong.open<String>('broken'),
      throwsA(isA<HiveEncryptionError>()),
    );

    // Nothing was deleted: the file is still there and the right key reads it.
    expect(await Hive.boxExists('broken'), isTrue);
    final reopened = await vault.open<String>('broken');
    expect(reopened.get('plate'), 'ABC123');
    await reopened.close();
  });

  test('Failure: a broken key read does not touch an existing box', () async {
    final plain = await Hive.openBox<String>('prefs');
    await plain.put('k', 'v');
    await plain.close();

    final vault = HiveVault(FakeKeyProvider(null));
    final box = await vault.open<String>('prefs');

    // No key: the box stays plain and readable, no migration attempted.
    expect(box.get('k'), 'v');
    await box.close();
  });

  test('Security: overlapping opens of a box never lose a write', () async {
    final vault = HiveVault(FakeKeyProvider(Hive.generateSecureKey()));

    for (var round = 0; round < 20; round++) {
      final name = 'overlap_$round';
      Future<void> write(int key) async =>
          (await vault.open<String>(name)).put(key, 'queued');

      // A new caller on every turn until the first open is over, so that some
      // arrive at each of its steps.
      var isOpen = false;
      final writes = [write(0).whenComplete(() => isOpen = true)];
      while (!isOpen) {
        await Future<void>.delayed(Duration.zero);
        writes.add(write(writes.length));
      }
      await Future.wait(writes);

      final box = await vault.open<String>(name);
      expect(box, hasLength(writes.length), reason: name);
    }
  });
}

/// Stands in for `flutter_secure_storage` so the test never touches a plugin.
class _FakeSecretStore implements SecretStore {
  _FakeSecretStore({this.failReads = false});

  final bool failReads;
  final Map<String, String> values = {};
  int writeCalls = 0;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('no crypto.subtle');
    return values[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    writeCalls++;
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
