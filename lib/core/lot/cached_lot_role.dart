import 'package:equatable/equatable.dart';

/// The signed-in user's role in the active lot, remembered on this device
/// with the lot selection so an offline cold start can still pick the right
/// UI. A UI hint only: the server re-checks the membership on every request.
class CachedLotRole extends Equatable {
  const CachedLotRole({
    required this.userKey,
    required this.lotId,
    required this.role,
  });

  /// Normalized username the role belongs to (another user never reuses it).
  final String userKey;
  final int lotId;

  /// `lot_members.role` (`operator` or `admin`).
  final String role;

  Map<String, Object> toJson() => {'user': userKey, 'lot': lotId, 'role': role};

  /// Null for anything that is not a complete cached entry.
  static CachedLotRole? fromJson(Object? json) {
    if (json is! Map) {
      return null;
    }
    final user = json['user'];
    final lot = json['lot'];
    final role = json['role'];
    if (user is! String || lot is! int || role is! String) {
      return null;
    }
    return CachedLotRole(userKey: user, lotId: lot, role: role);
  }

  @override
  List<Object?> get props => [userKey, lotId, role];
}
