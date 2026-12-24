import 'package:hive_ce/hive_ce.dart';

import '../../../core/storage/hive_encryption.dart';

import '../../../core/lot/lot_session.dart';
import '../domain/entities/category.dart';

abstract class CategoryLocalDataSource {
  Future<void> cacheAll(List<Category> categories);

  Future<List<Category>> readAll();

  /// Caches [category] for [lotId] (the active lot when `null`).
  Future<void> upsert(Category category, {int? lotId});

  Future<void> remove(int id, {int? lotId});
}

class HiveCategoryLocalDataSource implements CategoryLocalDataSource {
  HiveCategoryLocalDataSource(this._lots);

  final LotSession _lots;

  static const _boxName = 'categories';

  /// Read it before the first `await`: the lot can change while waiting.
  String _prefix([int? lotId]) => '${lotId ?? _lots.activeLotId ?? 1}_';

  /// Opens lazily on first use (returns the already-open box afterwards),
  /// so reads work on a cold start before any write happened.
  Future<Box<Category>> _box() => openEncryptedBox<Category>(_boxName);

  @override
  Future<void> cacheAll(List<Category> categories) async {
    final prefix = _prefix();
    final box = await _box();
    for (final key in box.keys.toList()) {
      if ('$key'.startsWith(prefix)) {
        await box.delete(key);
      }
    }
    for (final category in categories) {
      final id = category.id;
      if (id != null) {
        await box.put('$prefix$id', category);
      }
    }
  }

  @override
  Future<List<Category>> readAll() async {
    final prefix = _prefix();
    final box = await _box();
    return [
      for (final key in box.keys)
        if ('$key'.startsWith(prefix)) box.get(key)!,
    ];
  }

  @override
  Future<void> upsert(Category category, {int? lotId}) async {
    final id = category.id;
    if (id == null) {
      return;
    }
    final key = '${_prefix(lotId)}$id';
    final box = await _box();
    await box.put(key, category);
  }

  @override
  Future<void> remove(int id, {int? lotId}) async {
    final key = '${_prefix(lotId)}$id';
    final box = await _box();
    await box.delete(key);
  }
}
