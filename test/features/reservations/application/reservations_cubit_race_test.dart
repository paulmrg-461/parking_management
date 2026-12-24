import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/reservations/application/reservations_cubit.dart';
import 'package:parking_management/features/reservations/domain/entities/reservation.dart';

import '../../../helpers/fake_category_repository.dart';
import '../../../helpers/fake_reservation_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeReservationRepository {
  _GatedRepository() : super([sampleReservation()]);

  final reads = Gate();
  final writes = Gate();
  int createCalls = 0;

  @override
  Future<List<Reservation>> listActive() async {
    final rows = await super.listActive();
    await reads.pass();
    return rows;
  }

  @override
  Future<Reservation> create({
    required String plate,
    required int categoryId,
    required DateTime until,
    String? notes,
  }) async {
    createCalls++;
    await writes.pass();
    return super.create(plate: plate, categoryId: categoryId, until: until);
  }
}

void main() {
  late _GatedRepository repository;
  late ReservationsCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = ReservationsCubit(repository, FakeCategoryRepository());
    await cubit.load();
  });

  tearDown(() => cubit.close());

  ReservationsLoaded loaded() => cubit.state as ReservationsLoaded;
  Future<void> create() => cubit.create(
    plate: 'XYZ987',
    categoryId: 1,
    until: DateTime(2026, 12, 24, 18),
  );

  test(
    'Security: a double tap holds one space, even across a refresh',
    () async {
      repository.writes.hold();
      final first = create();
      final second = create();
      await cubit.load();
      final third = create();
      await pumpEventQueue();
      while (repository.writes.waiting > 0) {
        repository.writes.release();
      }
      await Future.wait([first, second, third]);

      expect(repository.createCalls, 1);
      expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
    },
  );

  test(
    'Failure: a cancelled hold leaves the list without the refresh',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.cancel(1);

      expect(loaded().lastAction, ReservationsAction.cancelled);
      expect(loaded().reservations, isEmpty);
    },
  );

  test(
    'Failure: a load older than a cancellation never brings it back',
    () async {
      repository.reads.hold();
      final loading = cubit.load();
      await pumpEventQueue();
      repository.reads.open();
      await cubit.cancel(1);
      repository.reads.release();
      await loading;

      expect(loaded().reservations, isEmpty);
    },
  );
}
