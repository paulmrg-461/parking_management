import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/vehicles/application/vehicles_cubit.dart';
import 'package:parking_management/features/vehicles/domain/commands/create_vehicle_command.dart';
import 'package:parking_management/features/vehicles/domain/commands/update_vehicle_command.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';

import '../../../helpers/fake_category_repository.dart';
import '../../../helpers/fake_vehicle_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeVehicleRepository {
  _GatedRepository(super.vehicles);

  final reads = Gate();
  final writes = Gate();
  int createCalls = 0;

  @override
  Future<PagedResult<Vehicle>> listPage({
    int offset = 0,
    int limit = defaultPageSize,
    String? query,
  }) async {
    final page = await super.listPage(
      offset: offset,
      limit: limit,
      query: query,
    );
    await reads.pass();
    return page;
  }

  @override
  Future<Vehicle> create(CreateVehicleCommand command) async {
    createCalls++;
    await writes.pass();
    return super.create(command);
  }
}

const _command = CreateVehicleCommand(plate: 'NEW001', categoryId: 1);

void main() {
  late _GatedRepository repository;
  late VehiclesCubit cubit;
  late List<Submission> outcomes;

  setUp(() async {
    repository = _GatedRepository(const [
      Vehicle(id: 1, plate: 'ABC001', categoryId: 1),
      Vehicle(id: 2, plate: 'ABC002', categoryId: 1),
      Vehicle(id: 3, plate: 'ABC003', categoryId: 1),
      Vehicle(id: 4, plate: 'XYZ001', categoryId: 1),
      Vehicle(id: 5, plate: 'XYZ002', categoryId: 1),
    ]);
    cubit = VehiclesCubit(
      repository,
      FakeCategoryRepository(),
      pageSize: 2,
      searchDebounce: Duration.zero,
    );
    await cubit.load();
    outcomes = [];
    Submission previous = const SubmissionIdle();
    cubit.stream.listen((state) {
      final next = state is VehiclesLoaded ? state.submission : null;
      if (next != null && next != previous) {
        previous = next;
        if (next is SubmissionSucceeded || next is SubmissionFailed) {
          outcomes.add(next);
        }
      }
    });
  });

  tearDown(() => cubit.close());

  VehiclesLoaded loaded() => cubit.state as VehiclesLoaded;
  List<String> plates() => [for (final row in loaded().vehicles) row.plate];

  test(
    'Failure: a failed refresh never reports the creation as failed',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.create(_command);
      await pumpEventQueue();

      expect(repository.createCalls, 1);
      expect(outcomes.single, isA<SubmissionSucceeded<Object?>>());
      expect(loaded().lastAction, VehiclesAction.created);
      expect(plates(), ['ABC001', 'ABC002']);
    },
  );

  test(
    'Failure: a deleted vehicle leaves the list without the refresh',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.delete(1);

      expect(loaded().submission, const SubmissionIdle());
      expect(plates(), ['ABC002']);
      expect(loaded().total, 4);
    },
  );

  test('Failure: an updated vehicle is shown without the refresh', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.update(const UpdateVehicleCommand(id: 1, brand: 'Mazda'));

    expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
    expect(loaded().vehicles.first.brand, 'Mazda');
  });

  test('Security: a double tap creates one vehicle', () async {
    repository.writes.hold();
    final first = cubit.create(_command);
    final second = cubit.create(_command);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);
    await pumpEventQueue();

    expect(repository.createCalls, 1);
    expect(outcomes, hasLength(1));
  });

  test(
    'Security: a pull to refresh does not re-enable a running creation',
    () async {
      repository.writes.hold();
      final first = cubit.create(_command);
      await pumpEventQueue();
      await cubit.load();
      final second = cubit.create(_command);
      await pumpEventQueue();
      while (repository.writes.waiting > 0) {
        repository.writes.release();
      }
      await Future.wait([first, second]);
      await pumpEventQueue();

      expect(repository.createCalls, 1);
      expect(outcomes, hasLength(1));
    },
  );

  test(
    'Failure: a page of the old search is not added to the new one',
    () async {
      repository.reads.hold();
      final more = cubit.loadMore();
      await pumpEventQueue();
      cubit.search('xyz');
      await pumpEventQueue();
      repository.reads.release(1);
      await pumpEventQueue();
      expect(plates(), ['XYZ001', 'XYZ002']);

      repository.reads.release();
      await more;

      expect(plates(), ['XYZ001', 'XYZ002']);
      expect(loaded().query, 'xyz');
      expect(loaded().total, 2);
    },
  );

  test('Failure: a late page never undoes a refreshed list', () async {
    repository.reads.hold();
    final more = cubit.loadMore();
    await pumpEventQueue();
    final deleting = cubit.delete(1);
    await pumpEventQueue();
    repository.reads.release(1);
    await deleting;
    repository.reads.release();
    await more;

    expect(plates(), ['ABC002', 'ABC003']);
    expect(loaded().loadingMore, isFalse);

    repository.reads.open();
    await cubit.loadMore();
    expect(plates(), ['ABC002', 'ABC003', 'XYZ001', 'XYZ002']);
  });

  test('Failure: a search typed during a write survives it', () async {
    repository.writes.hold();
    final creating = cubit.create(_command);
    await pumpEventQueue();
    repository.reads.hold();
    cubit.search('xyz');
    await pumpEventQueue();
    repository.writes.release();
    await pumpEventQueue();
    while (repository.reads.waiting > 0) {
      repository.reads.release();
    }
    await creating;
    await pumpEventQueue();

    expect(loaded().query, 'xyz');
    expect(plates(), ['XYZ001', 'XYZ002']);
    expect(outcomes, hasLength(1));
  });

  test(
    'Failure: a failed page is not the outcome of a running creation',
    () async {
      repository.reads.hold();
      final more = cubit.loadMore();
      repository.writes.hold();
      final creating = cubit.create(_command);
      await pumpEventQueue();
      repository.reads.fail(const NetworkFailure('offline'));
      await more;
      expect(loaded().submission.isInProgress, isTrue);
      expect(loaded().loadingMore, isFalse);

      repository.reads.open();
      repository.writes.release();
      await creating;
      await pumpEventQueue();
      expect(outcomes.single, isA<SubmissionSucceeded<Object?>>());
    },
  );
}
