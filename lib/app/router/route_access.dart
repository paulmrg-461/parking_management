import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/receipt/evidence_link.dart';
import '../../core/receipt/feedback_link.dart';
import '../../features/auth/application/auth_cubit.dart';
import '../../features/auth/domain/entities/user.dart';

const loginPath = '/login';
const homePath = '/';
const aboutPath = '/about';
const helpPath = '/help';
const preferencesPath = '/preferences';
const reservePath = '/reserve';
const renewPath = '/renew';
const validatePath = '/validate';

/// Operators get an ALLOWLIST (secure by default: any new route is
/// admin-only until added here). Check-in reads categories/vehicles through
/// repositories, so operators never need the management routes themselves.
/// Reservations are on the list: the front desk receives the web bookings and
/// hands the space to the customer, so it needs the board (create, cancel and
/// check-in from a hold).
const operatorRoutes = {
  homePath,
  '/check-in',
  '/check-out',
  '/damage-comparison',
  '/notifications',
  '/history',
  '/records',
  '/reservations',
  '/gate',
  '/barrier',
  '/shift',
  '/scan',
  '/contact',
  helpPath,
  preferencesPath,
};

/// Installation-wide screens (every lot, installation health): platform
/// admins only. A lot admin's `UserRole.admin` is not enough; the server
/// enforces the same split (`require_platform_admin`).
const platformRoutes = {'/lots', '/diagnostics'};

/// Route the router starts on.
///
/// On web the bootstrap splash runs before the router exists and takes over
/// navigation, which resets the engine's default route to `/`; the browser URL
/// is the only place a deep link (`/reserve?lot=1`, `/evidence?…`) survives.
/// Elsewhere the engine reports the launch route itself, so home is right.
String initialRouteFrom(Uri base, {bool web = kIsWeb}) {
  if (!web) {
    return homePath;
  }
  final path = base.path.isEmpty ? homePath : _normalize(base.path);
  return base.hasQuery ? '$path?${base.query}' : path;
}

/// Role-only check: never grants a [platformRoutes] page (that needs the
/// platform flag, see [canUserAccess]).
bool canAccess(UserRole role, String location) {
  final path = _normalize(location);
  if (platformRoutes.contains(path)) {
    return false;
  }
  return role == UserRole.admin || operatorRoutes.contains(path);
}

/// Full check for a signed-in [user]: platform routes need the platform flag,
/// everything else follows the lot role.
bool canUserAccess(User user, String location) =>
    platformRoutes.contains(_normalize(location))
    ? user.isPlatformAdmin
    : canAccess(user.role, location);

/// Query parameter carrying the page a signed-out user asked for.
const fromParam = 'from';

/// Pages reachable without a session. The evidence page is public: the
/// receipt QR carries the key (the plate).
const _publicPaths = {
  evidencePath,
  policiesPath,
  aboutPath,
  reservePath,
  renewPath,
  validatePath,
  feedbackPath,
};

/// Pure redirect policy for `GoRouter.redirect` (unit-testable).
///
/// [location] is the full location (path + query). A signed-out user is
/// sent to `/login?from=<location>` and, once signed in, back to that page
/// if their role may open it (home otherwise): a deep link survives the
/// login and an expired session.
String? authRedirect(AuthState auth, String location) {
  final path = _normalize(location);
  if (_publicPaths.contains(path)) {
    return null;
  }
  return switch (auth) {
    AuthAuthenticated(:final session) => _signedInRedirect(
      session.user,
      location,
    ),
    _ => path == loginPath ? null : _loginFor(location),
  };
}

String? _signedInRedirect(User user, String location) {
  if (_normalize(location) == loginPath) {
    return _returnTarget(user, location);
  }
  return canUserAccess(user, location) ? null : homePath;
}

String _loginFor(String location) {
  final target = _relative(location);
  if (target == homePath) {
    return loginPath;
  }
  return Uri(path: loginPath, queryParameters: {fromParam: target}).toString();
}

/// The `from` target only if it is a local page this role may open; anything
/// else (external URL, `//host`, admin page for an operator) goes home.
String _returnTarget(User user, String location) {
  final from = Uri.parse(location).queryParameters[fromParam];
  final safe =
      from != null &&
      _isLocal(from) &&
      _normalize(from) != loginPath &&
      canUserAccess(user, from);
  return safe ? from : homePath;
}

bool _isLocal(String target) {
  final uri = Uri.tryParse(target);
  return uri != null &&
      target.startsWith('/') &&
      !target.startsWith('//') &&
      !target.contains(r'\') &&
      !uri.hasScheme &&
      !uri.hasAuthority;
}

/// Path + query of [location], without scheme, host or fragment.
String _relative(String location) {
  final uri = Uri.parse(location);
  final path = _normalize(location);
  return uri.hasQuery ? '$path?${uri.query}' : path;
}

String _normalize(String location) {
  final path = Uri.parse(location).path;
  final trimmed = path.length > 1 && path.endsWith('/')
      ? path.substring(0, path.length - 1)
      : path;
  return trimmed.isEmpty ? homePath : trimmed;
}
