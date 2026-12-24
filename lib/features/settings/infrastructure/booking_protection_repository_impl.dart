import '../../../core/error/failure.dart';
import '../../../core/lot/lot_session.dart';
import '../domain/entities/booking_protection.dart';
import '../domain/repositories/booking_protection_repository.dart';
import 'booking_protection_remote_data_source.dart';
import 'parking_settings_local_data_source.dart';

class BookingProtectionRepositoryImpl implements BookingProtectionRepository {
  BookingProtectionRepositoryImpl(
    this._remote,
    this._settingsCache,
    this._lots,
  );

  final BookingProtectionRemoteDataSource _remote;
  final ParkingSettingsLocalDataSource _settingsCache;
  final LotSession _lots;

  @override
  Future<BookingProtection?> load() async {
    final lotId = _lots.activeLotId;
    if (lotId == null) {
      throw const ValidationFailure('Select a lot', 'LotRequiredError');
    }
    return (await _remote.fetch(lotId))?.protection;
  }

  @override
  Future<CaptchaServer> captchaServer() => _remote.captchaServer();

  @override
  Future<BookingProtection> save(
    BookingProtection next, {
    required BookingProtection base,
  }) async {
    final saved = await _remote.save(next, base: base);
    await _followRowVersion(saved.lotId);
    return saved;
  }

  /// The protection lives in the same row as the settings form, so saving it
  /// bumps the version that form edits from and its next save would be a false
  /// conflict. Exactly one bump over the cached copy is ours; anything more is
  /// someone else's edit and must stay a conflict. Best effort: the protection
  /// is already stored.
  Future<void> _followRowVersion(int lotId) async {
    if (_lots.activeLotId != lotId) {
      return;
    }
    try {
      final version = (await _remote.fetch(lotId))?.version;
      final cached = await _settingsCache.read();
      if (cached != null && version == cached.version + 1) {
        await _settingsCache.upsert(
          cached.copyWith(version: version),
          lotId: lotId,
        );
      }
    } on Failure {
      // The settings form then asks how to merge, as for any other edit.
    }
  }
}
