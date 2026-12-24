import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/categories/application/warm_categories.dart';
import 'package:parking_management/features/categories/domain/entities/category.dart';
import 'package:parking_management/features/categories/domain/repositories/category_repository.dart';

class _Repository extends Fake implements CategoryRepository {
  int reads = 0;
  Object? error;

  @override
  Future<List<Category>> list() async {
    reads++;
    final failure = error;
    if (failure != null) throw failure;
    return const [];
  }
}

void main() {
  test('Success: reads the list, which caches it', () async {
    final repository = _Repository();

    await WarmCategories(repository)();

    expect(repository.reads, 1);
  });

  test('Failure: a rejected read or a broken disk is not an error', () async {
    for (final error in [const ValidationFailure(), StateError('disk full')]) {
      await expectLater(
        WarmCategories(_Repository()..error = error)(),
        completes,
      );
    }
  });
}
