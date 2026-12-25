import 'package:hive_ce/hive_ce.dart';

/// Drops reference data cached for the previous user on logout.
///
/// The outbox is intentionally NOT cleared: queued work must still be
/// replayed. Each entry is stamped with the user who queued it and only that
/// user's session replays it (`UserScopedSyncOutbox`), so it waits on disk
/// until they sign in again; the next user never sends it with their token.
class SessionCacheCleaner {
  const SessionCacheCleaner();

  /// Hive boxes holding reference data, and the charges whose receipt was not
  /// seen (they only answer to the user who made them). Branding/settings are deliberately
  /// kept: they belong to the parking lot, not to the signed-in user.
  static const cacheBoxNames = [
    'vehicles',
    'categories',
    'tariffs',
    'monthly_passes',
    'notifications',
    'vehicle_history',
    'held_charges',
  ];

  Future<void> clear() async {
    for (final name in cacheBoxNames) {
      await Hive.deleteBoxFromDisk(name);
    }
  }
}
