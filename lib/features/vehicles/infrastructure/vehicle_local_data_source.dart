import 'package:hive_ce/hive_ce.dart';

import '../../../core/storage/hive_encryption.dart';

import '../../../core/lot/lot_session.dart';
import '../domain/entities/vehicle.dart';

abstract class VehicleLocalDataSource {
  Future<void> cacheAll(List<Vehicle> vehicles);

  Future<List<Vehicle>> readAll();

  /// Caches [vehicle] for [lotId] (the active lot when `null`).
  Future<void> upsert(Vehicle vehicle, {int? lotId});

  Future<void> remove(int id, {int? lotId});
}

/// Vehicles are shared between lots, but each lot only lists the ones it
/// served, so the cache is per lot like the other ones.
///
/// Older builds keyed the box by the vehicle id alone (an int). Nobody knows
/// the lot of those rows: they stay readable, so an offline start right after
/// the update still finds them, until a newer copy or a full list replaces them.
class HiveVehicleLocalDataSource implements VehicleLocalDataSource {
  HiveVehicleLocalDataSource(this._lots);

  final LotSession _lots;

  static const _boxName = 'vehicles';

  /// Read it before the first `await`: the lot can change while waiting.
  String _prefix([int? lotId]) => '${lotId ?? _lots.activeLotId ?? 1}_';

  /// Opens lazily on first use (returns the already-open box afterwards),
  /// so reads work on a cold start before any write happened.
  Future<Box<Vehicle>> _box() => openEncryptedBox<Vehicle>(_boxName);

  @override
  Future<void> cacheAll(List<Vehicle> vehicles) async {
    final prefix = _prefix();
    final box = await _box();
    await box.deleteAll([
      for (final key in box.keys)
        if (key is int || '$key'.startsWith(prefix)) key,
    ]);
    await box.putAll({
      for (final vehicle in vehicles)
        if (vehicle.id case final int id) '$prefix$id': vehicle,
    });
  }

  @override
  Future<List<Vehicle>> readAll() async {
    final prefix = _prefix();
    final box = await _box();
    final rows = [
      for (final key in box.keys)
        if (key is int || '$key'.startsWith(prefix)) box.get(key)!,
    ];
    return rows..sort((a, b) => a.id!.compareTo(b.id!));
  }

  @override
  Future<void> upsert(Vehicle vehicle, {int? lotId}) async {
    final id = vehicle.id;
    if (id == null) {
      return;
    }
    final key = '${_prefix(lotId)}$id';
    final box = await _box();
    await box.put(key, vehicle);
    await box.delete(id);
  }

  @override
  Future<void> remove(int id, {int? lotId}) async {
    final key = '${_prefix(lotId)}$id';
    final box = await _box();
    await box.deleteAll([key, id]);
  }
}
