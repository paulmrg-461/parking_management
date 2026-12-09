import '../../../../app/di/injection.dart';
import '../../../../core/storage/key_value_store.dart';
import '../../../reservations/domain/entities/reservation.dart';
import '../../../vehicles/domain/repositories/vehicle_repository.dart';

String _normalize(String plate) =>
    plate.replaceAll(RegExp(r'\s'), '').toUpperCase();

/// Known plates for the quick suggestions under the plate field. Repeat
/// customers type two letters and pick their plate. Loading waits for the
/// first two characters so opening check-in never downloads the vehicle page.
class KnownPlates {
  KnownPlates(this._repository);

  static const _pageSize = 200;
  static const _maxSuggestions = 4;

  final VehicleRepository? _repository;
  List<String> _plates = const [];
  bool loaded = false;
  bool loading = false;

  /// Fetches the plates once; a failure only disables the suggestions.
  /// Returns `true` when the list changed.
  Future<bool> load() async {
    final repository = _repository;
    if (repository == null) {
      loaded = true;
      return false;
    }
    if (loading) {
      return false;
    }
    loading = true;
    try {
      final page = await repository.listPage(offset: 0, limit: _pageSize);
      _plates = [for (final vehicle in page.items) vehicle.plate];
      return true;
    } catch (_) {
      // Suggestions are an extra; check-in keeps working without them.
      return false;
    } finally {
      // Mark the attempt as done so typing does not hammer a failing endpoint.
      loaded = true;
      loading = false;
    }
  }

  List<String> suggestionsFor(String text) {
    final typed = _normalize(text);
    if (typed.length < 2) {
      return const [];
    }
    return [
      for (final plate in _plates)
        if (_normalize(plate) != typed && _normalize(plate).startsWith(typed))
          plate,
    ].take(_maxSuggestions).toList();
  }
}

/// The active hold of [plate], if any.
Reservation? holdForPlate(List<Reservation> holds, String plate) {
  final normalized = _normalize(plate);
  if (normalized.isEmpty) {
    return null;
  }
  for (final hold in holds) {
    if (hold.plate.toUpperCase() == normalized) {
      return hold;
    }
  }
  return null;
}

/// Last plate checked in on this device ("repeat" shortcut).
abstract final class LastPlateStore {
  static const _box = 'preferences';
  static const _key = 'last_plate';

  static String? read() {
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return null;
    }
    final stored = serviceLocator<KeyValueStore>().get(_box, _key);
    return stored is String && stored.isNotEmpty ? stored : null;
  }

  static Future<void> write(String plate) async {
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return;
    }
    try {
      await serviceLocator<KeyValueStore>().put(_box, _key, plate);
    } catch (_) {
      // A preference is not worth an error dialog.
    }
  }
}
