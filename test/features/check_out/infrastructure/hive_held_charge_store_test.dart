import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:parking_management/core/storage/hive_encryption.dart';
import 'package:parking_management/core/storage/session_cache_cleaner.dart';
import 'package:parking_management/core/sync/write_attempt.dart';
import 'package:parking_management/features/check_out/domain/entities/held_charge.dart';
import 'package:parking_management/features/check_out/domain/entities/submitted_charge.dart';
import 'package:parking_management/features/check_out/infrastructure/hive_held_charge_store.dart';

void main() {
  late Directory directory;
  late DateTime now;
  String? user;

  HiveHeldChargeStore store() =>
      HiveHeldChargeStore(() async => user, clock: () => now);

  HeldCharge held(String key, {int? lotId = 1, Duration age = Duration.zero}) =>
      HeldCharge(
        plate: 'ABC123',
        since: now.subtract(age),
        hadCustomer: true,
        charge: SubmittedCharge(
          sessionId: 7,
          attempt: WriteAttempt(clientRef: key, lotId: lotId),
          paymentMethod: 'card',
          cardType: 'credit',
          discountAmount: 500,
          discountReason: 'cliente',
          lostTicket: true,
          lostTicketReason: 'perdido',
        ),
      );

  Future<List<String>> keys([int lotId = 1]) async => [
    for (final entry in await store().read(lotId))
      entry.charge.attempt.clientRef,
  ];

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('held_charges');
    Hive.init(directory.path);
    now = DateTime.utc(2026, 12, 24, 12);
    user = 'ana';
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('Success: a restart gives back exactly what was sent', () async {
    await store().save(held('a'));
    await Hive.close();
    Hive.init(directory.path);

    expect(await store().read(1), [held('a')]);
  });

  test('Success: oldest first, and a removed one is gone', () async {
    await store().save(held('new'));
    await store().save(held('old', age: const Duration(hours: 2)));
    await store().save(held('paid', age: const Duration(hours: 1)));

    await store().remove(['paid', 'unknown']);

    expect(await keys(), ['old', 'new']);
  });

  test('Failure: it is given up well before the server forgets it', () async {
    expect(HiveHeldChargeStore.maxAge, lessThan(const Duration(hours: 48)));
    await store().save(held('a'));

    now = now.add(HiveHeldChargeStore.maxAge);
    expect(await keys(), ['a']);
    now = now.add(const Duration(seconds: 1));
    expect(await keys(), isEmpty);
    expect(Hive.box<String>(HiveHeldChargeStore.boxName), isEmpty);
  });

  test('Failure: a date in the future has no known age', () async {
    await store().save(held('a'));

    now = now.subtract(const Duration(days: 3));

    expect(await keys(), isEmpty);
  });

  test('Failure: only the newest ones are kept', () async {
    for (var age = 0; age < HiveHeldChargeStore.capacity + 5; age++) {
      await store().save(held('$age', age: Duration(minutes: age)));
    }

    final kept = await keys();
    expect(kept, hasLength(HiveHeldChargeStore.capacity));
    expect(kept.last, '0');
    expect(kept.first, '${HiveHeldChargeStore.capacity - 1}');
  });

  test('Failure: an entry that cannot be read is dropped', () async {
    final box = await openEncryptedBox<String>(HiveHeldChargeStore.boxName);
    await box.put('broken', '{"user": "ana"}');
    await box.put('noise', '');
    await store().save(held('a'));

    expect(await keys(), ['a']);
    expect(box.keys, ['a']);
  });

  test('Security: another user or lot never gets it', () async {
    await store().save(held('a'));

    expect(await keys(2), isEmpty);
    user = 'beto';
    expect(await keys(), isEmpty);
    user = null;
    expect(await keys(), isEmpty);
    user = ' ANA ';
    expect(await keys(), ['a']);
  });

  test('Security: without a user or a lot nothing is written', () async {
    await store().save(held('no lot', lotId: null));
    user = null;
    await store().save(held('no user'));

    user = 'ana';
    expect(await keys(), isEmpty);
  });

  test('Security: signing out deletes the box', () async {
    await store().save(held('a'));

    await const SessionCacheCleaner().clear();

    expect(await Hive.boxExists(HiveHeldChargeStore.boxName), isFalse);
    expect(await keys(), isEmpty);
  });

  test('Security: buyer data and photos are not written', () async {
    await store().save(held('a'));

    final raw = Hive.box<String>(HiveHeldChargeStore.boxName).get('a')!;
    expect(raw, contains('"had_customer":true'));
    for (final word in ['document', 'email', 'photo', 'name']) {
      expect(raw, isNot(contains(word)));
    }
  });
}
