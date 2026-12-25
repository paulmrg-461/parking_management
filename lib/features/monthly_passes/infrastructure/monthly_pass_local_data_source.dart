import 'package:hive_ce/hive_ce.dart';

import '../../../core/storage/hive_encryption.dart';

import '../../../core/lot/lot_session.dart';
import '../domain/entities/monthly_pass.dart';

abstract class MonthlyPassLocalDataSource {
  Future<void> cacheAll(List<MonthlyPass> monthlyPasses);

  Future<List<MonthlyPass>> readAll();
}

/// Passes are lot-scoped, so the box key carries the lot (`<lotId>_<passId>`)
/// and reads only return the active lot's rows. This keeps the offline list
/// from mixing two sites without a schema change to the cached entity.
class HiveMonthlyPassLocalDataSource implements MonthlyPassLocalDataSource {
  HiveMonthlyPassLocalDataSource(this._lots);

  final LotSession _lots;

  static const _boxName = 'monthly_passes';

  Future<Box<MonthlyPass>> _box() => openEncryptedBox<MonthlyPass>(_boxName);

  /// Read it before the first `await`: the lot can change while waiting.
  String _prefix() => '${_lots.activeLotId ?? 1}_';

  @override
  Future<void> cacheAll(List<MonthlyPass> monthlyPasses) async {
    final prefix = _prefix();
    final box = await _box();
    for (final key in box.keys.toList()) {
      if ('$key'.startsWith(prefix)) {
        await box.delete(key);
      }
    }
    for (final monthlyPass in monthlyPasses) {
      final id = monthlyPass.id;
      if (id != null) {
        await box.put('$prefix$id', monthlyPass);
      }
    }
  }

  @override
  Future<List<MonthlyPass>> readAll() async {
    final prefix = _prefix();
    final box = await _box();
    return [
      for (final key in box.keys)
        if ('$key'.startsWith(prefix)) box.get(key)!,
    ];
  }
}
