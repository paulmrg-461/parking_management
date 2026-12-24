import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/categories/application/categories_cubit.dart';
import 'package:parking_management/features/categories/domain/entities/category.dart';

import '../../../helpers/fake_category_repository.dart';
import '../../../helpers/gate.dart';

const _car = Category(id: 1, name: 'carro');

class _GatedRepository extends FakeCategoryRepository {
  _GatedRepository() : super(const [_car]);

  final writes = Gate();
  int createCalls = 0;

  @override
  Future<Category> create(String name) async {
    createCalls++;
    await writes.pass();
    return super.create(name);
  }
}

void main() {
  late _GatedRepository repository;
  late CategoriesCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = CategoriesCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  test(
    'Failure: a failed refresh never reports the creation as failed',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.create('moto');

      expect(repository.createCalls, 1);
      expect(cubit.state, const CategoriesLoaded([_car]));
    },
  );

  test('Failure: saved changes are shown without the refresh', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.setCapacity(_car, 12);
    final state = cubit.state as CategoriesLoaded;
    expect(state.categories.single.capacity, 12);
    expect(state.submission, const SubmissionIdle());

    await cubit.delete(_car);
    expect(cubit.state, const CategoriesLoaded([]));
  });

  test(
    'Security: a double tap creates one category, even across a refresh',
    () async {
      repository.writes.hold();
      final first = cubit.create('moto');
      final second = cubit.create('moto');
      await cubit.load();
      final third = cubit.create('moto');
      await pumpEventQueue();
      while (repository.writes.waiting > 0) {
        repository.writes.release();
      }
      await Future.wait([first, second, third]);

      expect(repository.createCalls, 1);
    },
  );
}
