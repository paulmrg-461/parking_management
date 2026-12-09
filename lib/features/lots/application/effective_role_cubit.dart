import 'dart:async';

import '../../../core/lot/cached_lot_role.dart';
import '../../../core/lot/lot_context.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../auth/application/auth_cubit.dart';
import '../../auth/domain/entities/user.dart';
import 'effective_role.dart';
import 'lots_cubit.dart';

/// App-scoped: the signed-in user's role in the ACTIVE lot (see
/// [effectiveRole]). Re-evaluates on every sign-in/out and lot switch so the
/// router and the role-gated UI follow the lot, not the global profile role.
///
/// Until the memberships load (cold start, offline) it uses the role cached
/// with the lot selection for this same user and lot, else operator. The
/// server enforces every permission; this only picks the UI.
class EffectiveRoleCubit extends ResilientCubit<UserRole> {
  EffectiveRoleCubit(this._auth, this._lots, [this._cache])
    : super(UserRole.operator) {
    _subscriptions = [
      _auth.stream.listen((_) => refresh()),
      _lots.stream.listen((_) => refresh()),
    ];
    refresh();
  }

  final AuthCubit _auth;
  final LotsCubit _lots;
  final LotContext? _cache;
  late final List<StreamSubscription<Object?>> _subscriptions;
  CachedLotRole? _remembered;

  /// Computed from the live auth and lot states (never a stale emission), so
  /// a redirect evaluated mid-transition sees the right role.
  UserRole resolve() {
    final user = _signedInUser();
    return user == null
        ? UserRole.operator
        : effectiveRole(user, _activeLotRole(user));
  }

  void refresh() {
    _remember();
    emit(resolve());
  }

  User? _signedInUser() => switch (_auth.state) {
    AuthAuthenticated(:final session) => session.user,
    _ => null,
  };

  String? _activeLotRole(User user) => switch (_lots.state) {
    LotsLoaded(:final active) => active?.role,
    _ => _cache?.restoreRole(_keyOf(user)),
  };

  void _remember() {
    final user = _signedInUser();
    final lots = _lots.state;
    final active = lots is LotsLoaded ? lots.active : null;
    final cache = _cache;
    if (user == null || active == null || cache == null) {
      return;
    }
    final entry = CachedLotRole(
      userKey: _keyOf(user),
      lotId: active.id,
      role: active.role,
    );
    if (entry != _remembered) {
      _remembered = entry;
      unawaited(cache.rememberRole(entry));
    }
  }

  static String _keyOf(User user) => user.username.trim().toLowerCase();

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
