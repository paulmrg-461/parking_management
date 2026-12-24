import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/public_booking/domain/entities/public_booking.dart';
import 'package:parking_management/features/waitlist/application/public_waitlist_cubit.dart';
import 'package:parking_management/features/waitlist/domain/entities/public_waitlist.dart';
import 'package:parking_management/features/waitlist/domain/entities/waitlist_entry.dart';

import '../../../helpers/fake_public_waitlist_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakePublicWaitlistRepository {
  final lookupsGate = Gate();
  final writes = Gate();
  int claimCalls = 0;
  int leaveCalls = 0;

  @override
  Future<PublicWaitlistEntry?> lookup({
    required int lotId,
    required int entryId,
    required String phone,
  }) async {
    final found = await super.lookup(
      lotId: lotId,
      entryId: entryId,
      phone: phone,
    );
    await lookupsGate.pass();
    return found;
  }

  @override
  Future<PublicWaitlistEntry> join({
    required int lotId,
    required String plate,
    required int categoryId,
    required DateTime waitUntil,
    required int holdMinutes,
    required String phone,
    required String name,
    String? captchaToken,
  }) async {
    final joined = await super.join(
      lotId: lotId,
      plate: plate,
      categoryId: categoryId,
      waitUntil: waitUntil,
      holdMinutes: holdMinutes,
      phone: phone,
      name: name,
      captchaToken: captchaToken,
    );
    await writes.pass();
    return joined;
  }

  @override
  Future<PublicReservation> claim({
    required int lotId,
    required int entryId,
    required String phone,
  }) async {
    claimCalls++;
    await writes.pass();
    return super.claim(lotId: lotId, entryId: entryId, phone: phone);
  }

  @override
  Future<void> leave({
    required int lotId,
    required int entryId,
    required String phone,
  }) async {
    leaveCalls++;
    await writes.pass();
    return super.leave(lotId: lotId, entryId: entryId, phone: phone);
  }
}

void main() {
  late _GatedRepository repository;
  late PublicWaitlistCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = PublicWaitlistCubit(repository);
    await cubit.load(1);
    await cubit.lookup(7, '3001112233');
  });

  tearDown(() => cubit.close());

  PublicWaitlistReady ready() => cubit.state as PublicWaitlistReady;

  Future<void> join() => cubit.join(
    plate: 'NEW123',
    categoryId: 2,
    waitUntil: DateTime.utc(2026, 1, 1, 15),
    holdMinutes: 60,
    phone: '3009998877',
    name: 'Ana',
  );

  test('Failure: a poll in flight never undoes a claim', () async {
    repository.lookupsGate.hold();
    final polling = cubit.poll();
    await cubit.claim();
    expect(ready().claimed, isNotNull);

    repository.lookupsGate.release();
    await polling;

    expect(ready().claimed, isNotNull);
    expect(ready().entry?.isClaimed, isTrue);
  });

  test('Failure: a poll in flight never undoes leaving', () async {
    repository.lookupsGate.hold();
    final polling = cubit.poll();
    await cubit.leave();
    repository.lookupsGate.release();
    await polling;

    expect(ready().entry?.status, WaitlistStatus.left);
  });

  test(
    'Failure: a poll in flight never replaces a newly joined turn',
    () async {
      repository.lookupsGate.hold();
      final polling = cubit.poll();
      repository.entry = PublicWaitlistEntry(
        id: 8,
        plate: 'NEW123',
        categoryId: 2,
        categoryName: 'car',
        status: WaitlistStatus.waiting,
        position: 3,
        waitUntil: DateTime.utc(2026, 1, 1, 15),
        holdMinutes: 60,
        claimMinutes: 15,
        notifyChannel: WaitlistChannel.screen,
      );
      await join();
      repository.lookupsGate.release();
      await polling;

      expect(ready().entry?.id, 8);
    },
  );

  test('Failure: a poll keeps the running claim submitting', () async {
    repository.lookupsGate.hold();
    final before = cubit.poll();
    repository.writes.hold();
    final claiming = cubit.claim();
    await pumpEventQueue();
    repository.lookupsGate.release();
    await before;
    expect(ready().submitting, isTrue);

    // A tick of the timer while the claim is running.
    final during = cubit.poll();
    await pumpEventQueue();
    repository.writes.release();
    await claiming;
    while (repository.lookupsGate.waiting > 0) {
      repository.lookupsGate.release();
    }
    await during;

    expect(ready().submitting, isFalse);
    expect(ready().entry?.isClaimed, isTrue);
  });

  test('Security: a double tap claims, leaves and joins once', () async {
    repository.writes.hold();
    for (final action in [join, cubit.claim, cubit.leave]) {
      final both = Future.wait([action(), action()]);
      await pumpEventQueue();
      while (repository.writes.waiting > 0) {
        repository.writes.release();
      }
      await both;
    }

    expect(repository.joins, hasLength(1));
    expect(repository.claimCalls, 1);
    expect(repository.leaveCalls, 1);
  });
}
