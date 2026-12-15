import '../../auth/application/auth_cubit.dart';
import '../../auth/domain/entities/auth_session.dart';
import '../../auth/domain/entities/user.dart';

/// The role [user] holds in the ACTIVE lot, given that lot's
/// `lot_members.role` ([activeLotRole], null while unknown).
///
/// `users.role` is only the profile's headline role (0153): a user may be
/// admin of one lot and operator of another. Platform admins administer
/// every lot; anyone else gets the active lot's role, and an unknown or
/// unexpected value is the least privilege (operator).
UserRole effectiveRole(User user, String? activeLotRole) {
  if (user.isPlatformAdmin) {
    return UserRole.admin;
  }
  return activeLotRole == 'admin' ? UserRole.admin : UserRole.operator;
}

/// [auth] as the active lot sees it: the same session with the user's role
/// replaced by [role]. Signed-out states pass through unchanged.
AuthState withEffectiveRole(AuthState auth, UserRole role) => switch (auth) {
  AuthAuthenticated(:final session) => AuthAuthenticated(
    AuthSession(user: session.user.withRole(role), token: session.token),
  ),
  _ => auth,
};
