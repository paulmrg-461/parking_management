import 'package:hive_ce/hive_ce.dart';

import '../../../core/storage/hive_encryption.dart';
import '../domain/entities/held_charge.dart';
import '../domain/repositories/held_charge_store.dart';
import 'models/held_charge_dto.dart';

/// Encrypted box of held charges, one entry per idempotency key.
/// `SessionCacheCleaner` deletes it at sign-out.
class HiveHeldChargeStore implements HeldChargeStore {
  HiveHeldChargeStore(this._currentUser, {this._clock = DateTime.now});

  static const boxName = 'held_charges';

  /// Far more than a desk leaves unresolved.
  static const capacity = 20;

  /// The server forgets an idempotency key after 48 hours (0014); half of it
  /// leaves room for a clock that is wrong.
  static const maxAge = Duration(hours: 24);

  final Future<String?> Function() _currentUser;
  final DateTime Function() _clock;

  Future<Box<String>> _box() => openEncryptedBox<String>(boxName);

  @override
  Future<List<HeldCharge>> read(int lotId) async {
    final user = await _user();
    if (user == null) {
      return const [];
    }
    final box = await _box();
    await _dropUseless(box);
    return [
      for (final entry in _entries(box).values)
        if (entry.user == user && entry.held.charge.attempt.lotId == lotId)
          entry.held,
    ]..sort((a, b) => a.since.compareTo(b.since));
  }

  @override
  Future<void> save(HeldCharge held) async {
    final user = await _user();
    final attempt = held.charge.attempt;
    if (user == null || attempt.lotId == null) {
      return;
    }
    final box = await _box();
    await box.put(attempt.clientRef, HeldChargeDto.encode(held, user));
    await _dropUseless(box);
  }

  @override
  Future<void> remove(Iterable<String> clientRefs) async =>
      (await _box()).deleteAll(clientRefs);

  /// Too old, unreadable or over the limit (oldest first).
  Future<void> _dropUseless(Box<String> box) async {
    final fresh =
        _entries(box).entries.where((entry) => _isFresh(entry.value)).toList()
          ..sort((a, b) => b.value.held.since.compareTo(a.value.held.since));
    final kept = {for (final entry in fresh.take(capacity)) entry.key};
    final useless = box.keys.where((key) => !kept.contains(key)).toList();
    if (useless.isNotEmpty) {
      await box.deleteAll(useless);
    }
  }

  /// A date in the future means the clock moved: its age is unknown.
  bool _isFresh(({String user, HeldCharge held}) entry) =>
      _clock().difference(entry.held.since).abs() <= maxAge;

  static Map<dynamic, ({String user, HeldCharge held})> _entries(
    Box<String> box,
  ) => {
    for (final key in box.keys)
      if (HeldChargeDto.decode(box.get(key) ?? '') case final entry?)
        key: entry,
  };

  /// Same normalization as the outbox (`UserScopedSyncOutbox`).
  Future<String?> _user() async {
    final user = (await _currentUser())?.trim().toLowerCase();
    return user == null || user.isEmpty ? null : user;
  }
}
