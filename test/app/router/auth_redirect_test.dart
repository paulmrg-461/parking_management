import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/app/router/route_access.dart';
import 'package:parking_management/core/receipt/feedback_link.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/auth_session.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';

AuthAuthenticated _as(UserRole role, {bool platform = false}) =>
    AuthAuthenticated(
      AuthSession(
        user: User(
          id: 1,
          username: 'u',
          displayName: 'U',
          role: role,
          isPlatformAdmin: platform,
        ),
        token: 't',
      ),
    );

const _platformOnly = ['/lots', '/diagnostics'];

const _adminOnly = [
  '/users',
  '/reports',
  '/satisfaction',
  '/categories',
  '/tariffs',
  '/vehicles',
  '/monthly-passes',
  '/settings',
];

void main() {
  group('authRedirect', () {
    test('Success: authenticated users reach their allowed routes', () {
      expect(authRedirect(_as(UserRole.operator), '/'), isNull);
      expect(authRedirect(_as(UserRole.operator), '/check-in'), isNull);
      expect(authRedirect(_as(UserRole.operator), '/check-out'), isNull);
      expect(authRedirect(_as(UserRole.operator), '/scan'), isNull);
      expect(authRedirect(_as(UserRole.operator), '/contact'), isNull);
      for (final route in _adminOnly) {
        expect(authRedirect(_as(UserRole.admin), route), isNull, reason: route);
      }
    });

    test('Success: an authenticated user on /login is sent home', () {
      expect(authRedirect(_as(UserRole.admin), '/login'), '/');
    });

    test('Failure: unauthenticated/loading/failed states go to /login', () {
      expect(authRedirect(const AuthUnauthenticated(), '/'), '/login');
      expect(
        authRedirect(const AuthInitial(), '/check-in'),
        '/login?from=%2Fcheck-in',
      );
      expect(
        authRedirect(const AuthLoading(), '/users'),
        '/login?from=%2Fusers',
      );
      expect(authRedirect(const AuthFailure('x'), '/login'), isNull);
      expect(authRedirect(const AuthUnauthenticated(), '/login'), isNull);
    });

    test('Success: operators reach the gate inbox', () {
      expect(authRedirect(_as(UserRole.operator), '/gate'), isNull);
      expect(canAccess(UserRole.operator, '/gate'), isTrue);
    });

    test('Success: operators reach the barrier page', () {
      expect(authRedirect(_as(UserRole.operator), '/barrier'), isNull);
      expect(canAccess(UserRole.operator, '/barrier'), isTrue);
      expect(canAccess(UserRole.admin, '/barrier'), isTrue);
    });

    test('Failure: only admins open the gate settings', () {
      expect(canAccess(UserRole.operator, '/gate-settings'), isFalse);
      expect(canAccess(UserRole.admin, '/gate-settings'), isTrue);
      expect(authRedirect(_as(UserRole.operator), '/gate-settings'), '/');
    });

    test('Success: operators run the reservations board', () {
      expect(authRedirect(_as(UserRole.operator), '/reservations'), isNull);
      expect(canAccess(UserRole.operator, '/reservations'), isTrue);
    });

    test('Success: the public booking page needs no session', () {
      expect(authRedirect(const AuthUnauthenticated(), reservePath), isNull);
      expect(
        authRedirect(const AuthUnauthenticated(), '/reserve?lot=1'),
        isNull,
      );
    });

    test('Security: devices are admin only', () {
      expect(canAccess(UserRole.operator, '/devices'), isFalse);
      expect(canAccess(UserRole.admin, '/devices'), isTrue);
    });

    test('Success: operators can open the damage comparison', () {
      expect(canAccess(UserRole.operator, '/damage-comparison'), isTrue);
      expect(canAccess(UserRole.operator, '/report-assistant'), isFalse);
    });

    test('Security: the report assistant is admin only', () {
      expect(canAccess(UserRole.operator, '/report-assistant'), isFalse);
      expect(
        authRedirect(_as(UserRole.operator), '/report-assistant'),
        homePath,
      );
      expect(canAccess(UserRole.admin, '/report-assistant'), isTrue);
    });

    test('Security: invoicing is admin only', () {
      expect(canAccess(UserRole.operator, '/invoicing'), isFalse);
      expect(authRedirect(_as(UserRole.operator), '/invoicing'), homePath);
      expect(canAccess(UserRole.admin, '/invoicing'), isTrue);
    });

    test('Security: loyalty is admin only', () {
      expect(canAccess(UserRole.operator, '/loyalty'), isFalse);
      expect(authRedirect(_as(UserRole.operator), '/loyalty'), homePath);
      expect(canAccess(UserRole.admin, '/loyalty'), isTrue);
    });

    test('Security: dynamic pricing is admin only', () {
      expect(canAccess(UserRole.operator, '/pricing'), isFalse);
      expect(authRedirect(_as(UserRole.operator), '/pricing'), homePath);
      expect(canAccess(UserRole.admin, '/pricing'), isTrue);
    });

    test('Success: the merchant validation page is public and not an operator route', () {
      expect(authRedirect(const AuthUnauthenticated(), validatePath), isNull);
      expect(
        authRedirect(const AuthUnauthenticated(), '/validate?m=${'a' * 48}'),
        isNull,
      );
      expect(canAccess(UserRole.operator, validatePath), isFalse);
      expect(canAccess(UserRole.operator, '/merchants'), isFalse);
    });

    test(
      'Success: the renewal page needs no session and is not an operator route',
      () {
        expect(authRedirect(const AuthUnauthenticated(), renewPath), isNull);
        expect(
          authRedirect(const AuthUnauthenticated(), '/renew?t=${'a' * 48}'),
          isNull,
        );
        expect(canAccess(UserRole.operator, renewPath), isFalse);
      },
    );

    test('Security: the survey page is public (plate-keyed link)', () {
      expect(authRedirect(const AuthUnauthenticated(), feedbackPath), isNull);
      expect(
        authRedirect(
          const AuthUnauthenticated(),
          '/feedback?session=7&plate=ABC123',
        ),
        isNull,
      );
      expect(authRedirect(_as(UserRole.operator), feedbackPath), isNull);
    });

    test('Security: operators cannot open the satisfaction report', () {
      expect(authRedirect(_as(UserRole.operator), '/satisfaction'), '/');
      expect(canAccess(UserRole.operator, '/satisfaction'), isFalse);
      expect(authRedirect(_as(UserRole.admin), '/satisfaction'), isNull);
    });

    test('Security: the evidence page is public (plate-keyed link)', () {
      expect(authRedirect(const AuthUnauthenticated(), '/evidence'), isNull);
      expect(
        authRedirect(
          const AuthUnauthenticated(),
          '/evidence?session=43&plate=ABC123',
        ),
        isNull,
      );
      expect(authRedirect(_as(UserRole.operator), '/evidence'), isNull);
      expect(authRedirect(_as(UserRole.admin), '/evidence'), isNull);
      expect(authRedirect(const AuthUnauthenticated(), '/policies'), isNull);
      expect(authRedirect(_as(UserRole.operator), '/policies'), isNull);
    });

    test('Success: operators can open the help center and settings', () {
      expect(authRedirect(_as(UserRole.operator), '/help'), isNull);
      expect(canAccess(UserRole.operator, '/help'), isTrue);
      expect(authRedirect(_as(UserRole.operator), '/preferences'), isNull);
      expect(canAccess(UserRole.operator, '/preferences'), isTrue);
    });

    test('Security: the developer page is public', () {
      expect(authRedirect(const AuthUnauthenticated(), '/about'), isNull);
      expect(authRedirect(_as(UserRole.operator), '/about'), isNull);
      expect(authRedirect(_as(UserRole.admin), '/about'), isNull);
    });

    test('Security: operators are bounced from every admin-only route', () {
      for (final route in _adminOnly) {
        expect(authRedirect(_as(UserRole.operator), route), '/', reason: route);
        expect(
          authRedirect(_as(UserRole.operator), '$route/'),
          '/',
          reason: route,
        );
        expect(
          authRedirect(_as(UserRole.operator), '$route/5'),
          '/',
          reason: route,
        );
      }
    });

    test(
      'Security: operator access is an allowlist (unknown routes denied)',
      () {
        expect(authRedirect(_as(UserRole.operator), '/something-new'), '/');
        expect(canAccess(UserRole.operator, '/check-in'), isTrue);
        expect(canAccess(UserRole.operator, '/check-inx'), isFalse);
      },
    );
  });

  group('initialRouteFrom', () {
    test('Success: web keeps the deep link and its query', () {
      expect(
        initialRouteFrom(Uri.parse('http://host/reserve?lot=1'), web: true),
        '/reserve?lot=1',
      );
      expect(
        initialRouteFrom(
          Uri.parse('http://host/evidence?session=4&plate=ABC123'),
          web: true,
        ),
        '/evidence?session=4&plate=ABC123',
      );
      expect(
        initialRouteFrom(Uri.parse('http://host/policies/?lot=1'), web: true),
        '/policies?lot=1',
      );
    });

    test('Success: web at the root starts home', () {
      expect(initialRouteFrom(Uri.parse('http://host/'), web: true), '/');
      expect(initialRouteFrom(Uri.parse('http://host'), web: true), '/');
    });

    test('Success: mobile uses the engine launch route (home)', () {
      expect(
        initialRouteFrom(Uri.parse('http://host/reserve?lot=1')),
        '/',
        reason: 'kIsWeb is false outside a browser',
      );
    });
  });

  group('deep link across login', () {
    test('Success: a signed-out deep link comes back after login', () {
      final login = authRedirect(
        const AuthUnauthenticated(expired: true),
        '/check-out?session=42',
      );
      expect(login, '/login?from=%2Fcheck-out%3Fsession%3D42');

      expect(
        authRedirect(_as(UserRole.operator), login!),
        '/check-out?session=42',
      );
    });

    test('Failure: no or a broken from param lands home', () {
      expect(authRedirect(_as(UserRole.operator), '/login'), '/');
      expect(authRedirect(_as(UserRole.operator), '/login?from='), '/');
      expect(authRedirect(_as(UserRole.operator), '/login?from=%2Flogin'), '/');
    });

    test('Security: from never escapes the app nor the role allowlist', () {
      for (final target in [
        'https://evil.example/x',
        '//evil.example/x',
        r'/\evil.example',
        'javascript:alert(1)',
      ]) {
        final location = Uri(
          path: '/login',
          queryParameters: {'from': target},
        ).toString();
        expect(
          authRedirect(_as(UserRole.admin), location),
          '/',
          reason: target,
        );
      }
      expect(authRedirect(_as(UserRole.operator), '/login?from=%2Fusers'), '/');
      expect(
        authRedirect(_as(UserRole.admin), '/login?from=%2Fusers'),
        '/users',
      );
    });

    test('Success: the login page itself keeps its from param', () {
      expect(
        authRedirect(const AuthLoading(), '/login?from=%2Fcheck-in'),
        isNull,
      );
    });
  });

  group('platform routes', () {
    test('Success: a platform admin reaches platform and lot routes', () {
      final owner = _as(UserRole.admin, platform: true);
      for (final route in [..._platformOnly, ..._adminOnly]) {
        expect(authRedirect(owner, route), isNull, reason: route);
      }
      expect(authRedirect(owner, '/login?from=/lots'), '/lots');
    });

    test('Failure: a lot admin keeps the lot-level admin routes', () {
      for (final route in _adminOnly) {
        expect(authRedirect(_as(UserRole.admin), route), isNull, reason: route);
      }
      expect(authRedirect(_as(UserRole.admin), '/audit'), isNull);
    });

    test('Security: a lot admin is bounced from platform-only routes', () {
      for (final route in _platformOnly) {
        expect(authRedirect(_as(UserRole.admin), route), '/', reason: route);
        expect(authRedirect(_as(UserRole.admin), '$route/'), '/');
        expect(canAccess(UserRole.admin, route), isFalse, reason: route);
        expect(authRedirect(_as(UserRole.operator), route), '/');
      }
      expect(authRedirect(_as(UserRole.admin), '/login?from=/lots'), '/');
    });
  });
}
