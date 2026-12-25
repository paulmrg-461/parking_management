import 'package:hive_ce/hive_ce.dart';

import '../../../core/storage/hive_encryption.dart';

import '../../../core/lot/lot_session.dart';
import '../domain/entities/tariff.dart';

abstract class TariffLocalDataSource {
  Future<void> cacheAll(List<Tariff> tariffs);

  Future<List<Tariff>> readAll();

  /// Caches [tariff] for [lotId] (the active lot when `null`).
  Future<void> upsert(Tariff tariff, {int? lotId});

  Future<void> remove(int id, {int? lotId});
}

class HiveTariffLocalDataSource implements TariffLocalDataSource {
  HiveTariffLocalDataSource(this._lots);

  final LotSession _lots;

  static const _boxName = 'tariffs';

  /// Read it before the first `await`: the lot can change while waiting.
  String _prefix([int? lotId]) => '${lotId ?? _lots.activeLotId ?? 1}_';

  /// Opens lazily on first use (returns the already-open box afterwards),
  /// so reads work on a cold start before any write happened.
  Future<Box<Tariff>> _box() => openEncryptedBox<Tariff>(_boxName);

  @override
  Future<void> cacheAll(List<Tariff> tariffs) async {
    final prefix = _prefix();
    final box = await _box();
    for (final key in box.keys.toList()) {
      if ('$key'.startsWith(prefix)) {
        await box.delete(key);
      }
    }
    for (final tariff in tariffs) {
      final id = tariff.id;
      if (id != null) {
        await box.put('$prefix$id', tariff);
      }
    }
  }

  @override
  Future<List<Tariff>> readAll() async {
    final prefix = _prefix();
    final box = await _box();
    return [
      for (final key in box.keys)
        if ('$key'.startsWith(prefix)) box.get(key)!,
    ];
  }

  @override
  Future<void> upsert(Tariff tariff, {int? lotId}) async {
    final id = tariff.id;
    if (id == null) {
      return;
    }
    final key = '${_prefix(lotId)}$id';
    final box = await _box();
    await box.put(key, tariff);
  }

  @override
  Future<void> remove(int id, {int? lotId}) async {
    final key = '${_prefix(lotId)}$id';
    final box = await _box();
    await box.delete(key);
  }
}
