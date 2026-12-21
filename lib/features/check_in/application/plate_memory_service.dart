import '../../../core/storage/key_value_store.dart';

/// Remembers the last plate checked in on this device ("repeat" shortcut).
/// Tolerates a missing or failing store: a preference is never worth an error.
class PlateMemoryService {
  PlateMemoryService(this._store);

  static const _box = 'preferences';
  static const _key = 'last_plate';

  final KeyValueStore _store;

  String? readLastPlate() {
    final stored = _store.get(_box, _key);
    return stored is String && stored.isNotEmpty ? stored : null;
  }

  Future<void> writeLastPlate(String plate) async {
    try {
      await _store.put(_box, _key, plate);
    } catch (_) {
      // A preference is not worth an error dialog.
    }
  }
}
