import 'dart:developer' as developer;

import '../domain/repositories/category_repository.dart';

/// Reads the categories of the active lot ahead of time so that they are
/// cached: without them a plate never seen before cannot be registered
/// offline. It is an extra, so it never fails; the next lookup asks again.
class WarmCategories {
  const WarmCategories(this._categories);

  final CategoryRepository _categories;

  Future<void> call() async {
    try {
      await _categories.list();
    } on Object catch (error, stackTrace) {
      developer.log(
        'categories not cached',
        name: 'categories',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
