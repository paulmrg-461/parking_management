import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/categories/domain/entities/category.dart';
import 'package:parking_management/features/tariffs/application/tariffs_cubit.dart';
import 'package:parking_management/features/tariffs/domain/commands/create_tariff_command.dart';
import 'package:parking_management/features/tariffs/domain/entities/tariff.dart';

import '../../../helpers/fake_category_repository.dart';
import '../../../helpers/fake_tariff_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeTariffRepository {
  final reads = Gate();
  final writes = Gate();
  int createCalls = 0;

  @override
  Future<List<Tariff>> list() async {
    final rows = await super.list();
    await reads.pass();
    return rows;
  }

  @override
  Future<Tariff> create(CreateTariffCommand command) async {
    createCalls++;
    await writes.pass();
    return super.create(command);
  }
}

const _command = CreateTariffCommand(
  categoryId: 1,
  type: TariffType.daily,
  amount: 20000,
);

void main() {
  late _GatedRepository repository;
  late TariffsCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = TariffsCubit(
      repository,
      FakeCategoryRepository(const [Category(id: 1, name: 'carro')]),
    );
    await cubit.load();
  });

  tearDown(() => cubit.close());

  TariffsLoaded loaded() => cubit.state as TariffsLoaded;

  test(
    'Failure: a failed refresh never reports the creation as failed',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.create(_command);

      expect(repository.createCalls, 1);
      expect(loaded().submission, const SubmissionIdle());
      expect(loaded().tariffs, const [hourlyTariff]);
    },
  );

  test(
    'Failure: a deleted tariff leaves the list without the refresh',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.delete(1);

      expect(loaded().submission, const SubmissionIdle());
      expect(loaded().tariffs, isEmpty);
    },
  );

  test(
    'Security: a double tap creates one tariff, even across a refresh',
    () async {
      repository.writes.hold();
      final first = cubit.create(_command);
      final second = cubit.create(_command);
      await cubit.load();
      final third = cubit.create(_command);
      await pumpEventQueue();
      while (repository.writes.waiting > 0) {
        repository.writes.release();
      }
      await Future.wait([first, second, third]);

      expect(repository.createCalls, 1);
    },
  );

  test('Failure: a load older than the write never undoes it', () async {
    repository.writes.hold();
    final creating = cubit.create(_command);
    await pumpEventQueue();
    repository.reads.hold();
    final loading = cubit.load();
    await pumpEventQueue();
    repository.reads.open();
    repository.writes.release();
    await creating;
    repository.reads.release();
    await loading;

    expect(loaded().tariffs, hasLength(2));
  });
}
