import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/public_booking/domain/entities/public_booking.dart';
import 'package:parking_management/features/waitlist/application/waitlist_cubit.dart';
import 'package:parking_management/features/waitlist/domain/entities/waitlist_entry.dart';

import '../../../helpers/fake_waitlist_repository.dart';
import '../../../helpers/gate.dart';

WaitlistEntry _entry(int id) => WaitlistEntry(
  id: id,
  plate: 'ABC10$id',
  categoryId: 2,
  categoryName: 'car',
  customerName: 'Ana',
  customerPhone: '300111223$id',
  status: WaitlistStatus.offered,
  waitUntil: DateTime.utc(2026, 1, 1, 15),
  holdMinutes: 60,
  position: id,
  createdAt: DateTime.utc(2026, 1, 1, 10),
);

class _GatedRepository extends FakeWaitlistRepository {
  final writes = Gate();

  @override
  Future<PublicReservation> claim(int id) async {
    final reservation = await super.claim(id);
    await writes.pass();
    return reservation;
  }
}

void main() {
  late _GatedRepository repository;
  late WaitlistCubit cubit;

  setUp(() async {
    repository = _GatedRepository()..entries = [_entry(1), _entry(2)];
    cubit = WaitlistCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  WaitlistLoaded loaded() => cubit.state as WaitlistLoaded;

  test(
    'Failure: a failed refresh never hides the space that was given',
    () async {
      repository.listError = const NetworkFailure('offline');

      final reservation = await cubit.claim(1);

      expect(reservation?.id, 901);
      expect(loaded().submission, isA<SubmissionSucceeded>());
      expect(loaded().entries.map((entry) => entry.id), [2]);
    },
  );

  test(
    'Failure: a removed turn leaves the queue without the refresh',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.remove(2);

      expect(loaded().submission, isA<SubmissionSucceeded>());
      expect(loaded().entries.map((entry) => entry.id), [1]);
    },
  );

  test(
    'Security: a double tap gives the space once, even across a reload',
    () async {
      repository.writes.hold();
      final first = cubit.claim(1);
      final second = cubit.claim(1);
      await cubit.load();
      final third = cubit.claim(1);
      await pumpEventQueue();
      while (repository.writes.waiting > 0) {
        repository.writes.release();
      }
      await Future.wait([first, second, third]);

      expect(repository.claimed, [1]);
    },
  );
}
