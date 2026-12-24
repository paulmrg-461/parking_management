import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/auth_session.dart';
import 'package:parking_management/features/auth/domain/entities/pin_check.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';

import '../../../helpers/cubit_errors.dart';
import '../../../helpers/fake_auth_repository.dart';

/// Local storage is broken: nothing it answers is a [Failure].
class _BrokenAuthRepository extends FakeAuthRepository {
  @override
  Future<AuthSession> login(String username, String pin) async =>
      throw Exception('storage');

  @override
  Future<AuthSession?> restoreSession() async => throw StateError('storage');
}

void main() {
  group('AuthCubit', () {
    test('login success emits authenticated state', () async {
      final cubit = AuthCubit(FakeAuthRepository());

      await cubit.login('juan', '123456');

      expect(cubit.state, isA<AuthAuthenticated>());
      final session = (cubit.state as AuthAuthenticated).session;
      expect(session.user.username, 'juan');
    });

    test(
      'Success: login kicks the offline outbox once a token exists',
      () async {
        var flushes = 0;
        final cubit = AuthCubit(
          FakeAuthRepository(),
          AuthHooks(signedIn: {'flush': () async => flushes++}),
        );

        await cubit.login('juan', '123456');
        await Future<void>.delayed(Duration.zero);

        expect(flushes, 1);
      },
    );

    test('login failure emits failure state', () async {
      final cubit = AuthCubit(
        FakeAuthRepository(loginError: const AuthenticationFailure('Invalid')),
      );

      await cubit.login('juan', '000000');

      expect(cubit.state, isA<AuthFailure>());
    });

    test('restore without session emits unauthenticated', () async {
      final cubit = AuthCubit(FakeAuthRepository(sessionToRestore: null));

      await cubit.restore();

      expect(cubit.state, isA<AuthUnauthenticated>());
    });

    test(
      'restore with session emits authenticated and logout clears',
      () async {
        final repository = FakeAuthRepository(
          sessionToRestore: const AuthSession(
            user: User(
              id: 1,
              username: 'juan',
              displayName: 'Juan',
              role: UserRole.admin,
            ),
            token: 'token',
          ),
        );
        final cubit = AuthCubit(repository);

        await cubit.restore();
        expect(cubit.state, isA<AuthAuthenticated>());

        await cubit.logout();
        expect(cubit.state, isA<AuthUnauthenticated>());
        expect((cubit.state as AuthUnauthenticated).expired, isFalse);
      },
    );
    test('sessionExpired logs out an authenticated user', () async {
      final repository = FakeAuthRepository(
        sessionToRestore: const AuthSession(
          user: User(
            id: 1,
            username: 'juan',
            displayName: 'Juan',
            role: UserRole.operator,
          ),
          token: 'token',
        ),
      );
      final cubit = AuthCubit(repository);
      await cubit.restore();

      await cubit.sessionExpired();

      expect(cubit.state, isA<AuthUnauthenticated>());
      expect((cubit.state as AuthUnauthenticated).expired, isTrue);
      expect(repository.sessionToRestore, isNull);
    });

    test(
      'sessionExpired is a no-op while not authenticated (login screen)',
      () async {
        final cubit = AuthCubit(
          FakeAuthRepository(
            loginError: const AuthenticationFailure('Invalid'),
          ),
        );
        await cubit.login('juan', '000000');

        await cubit.sessionExpired();

        expect(cubit.state, isA<AuthFailure>());
      },
    );

    test('Failure: a 429 shows the backend detail with minutes left', () async {
      final cubit = AuthCubit(
        FakeAuthRepository(
          loginError: const RateLimitedFailure(
            'Too many attempts, try later · Retry in 3 min',
            retryAfter: Duration(seconds: 150),
          ),
        ),
      );

      await cubit.login('juan', '000000');

      expect(
        cubit.state,
        const AuthFailure('Too many attempts, try later · Retry in 3 min'),
      );
    });
  });

  test('Success: the lot is selected before the session is exposed', () async {
    final events = <String>[];
    final cubit = AuthCubit(
      FakeAuthRepository(),
      AuthHooks(sessionReady: () async => events.add('lot')),
    );
    addTearDown(cubit.close);
    final subscription = cubit.stream.listen((state) {
      if (state is AuthAuthenticated) {
        events.add('authenticated');
      }
    });

    await cubit.login('juan', '123456');
    await Future<void>.delayed(Duration.zero);
    await subscription.cancel();

    expect(events, ['lot', 'authenticated']);
  });

  test('Failure: a broken lot lookup does not block sign-in', () async {
    final cubit = AuthCubit(
      FakeAuthRepository(),
      AuthHooks(sessionReady: () async => throw StateError('offline')),
    );
    addTearDown(cubit.close);

    await cubit.login('juan', '123456');

    expect(cubit.state, isA<AuthAuthenticated>());
  });

  _lifecycleTests();
  _pinTests();
}

const _juan = AuthSession(
  user: User(
    id: 1,
    username: 'juan',
    displayName: 'Juan',
    role: UserRole.operator,
  ),
  token: 'token',
);

void _lifecycleTests() {
  group('AuthCubit lifecycle hooks', () {
    test(
      'Failure: a failing sign-in step never skips the following ones',
      () async {
        final ran = <String>[];
        final cubit = AuthCubit(
          FakeAuthRepository(),
          AuthHooks(
            signedIn: {
              'flush': () async => throw const NetworkFailure(),
              'push': () async => ran.add('push'),
              'branding': () async => ran.add('branding'),
            },
          ),
        );
        addTearDown(cubit.close);

        await cubit.login('juan', '123456');
        await Future<void>.delayed(Duration.zero);

        expect(ran, ['push', 'branding']);
        expect(cubit.state, isA<AuthAuthenticated>());
      },
    );

    test(
      'Success: a cold-start restore runs the sign-in steps (push)',
      () async {
        final ran = <String>[];
        final cubit = AuthCubit(
          FakeAuthRepository(sessionToRestore: _juan),
          AuthHooks(signedIn: {'push': () async => ran.add('push')}),
        );
        addTearDown(cubit.close);

        await cubit.restore();
        await Future<void>.delayed(Duration.zero);

        expect(ran, ['push']);
      },
    );

    test('Success: restore without a session runs no sign-in step', () async {
      final ran = <String>[];
      final cubit = AuthCubit(
        FakeAuthRepository(),
        AuthHooks(signedIn: {'push': () async => ran.add('push')}),
      );
      addTearDown(cubit.close);

      await cubit.restore();
      await Future<void>.delayed(Duration.zero);

      expect(ran, isEmpty);
    });

    test('Failure: an offline sign-out still ends unauthenticated', () async {
      final cubit = AuthCubit(
        FakeAuthRepository(
          sessionToRestore: _juan,
          logoutError: const NetworkFailure('offline'),
        ),
        AuthHooks(
          signingOut: {'push': () async => throw const NetworkFailure()},
        ),
      );
      addTearDown(cubit.close);
      await cubit.restore();

      await expectLater(cubit.logout(), completes);

      expect(cubit.state, const AuthUnauthenticated());
    });

    test(
      'Security: sign-out steps run while the session still exists',
      () async {
        final repository = FakeAuthRepository(sessionToRestore: _juan);
        final seen = <bool>[];
        final cubit = AuthCubit(
          repository,
          AuthHooks(
            signingOut: {
              'push': () async => seen.add(repository.sessionToRestore != null),
            },
          ),
        );
        addTearDown(cubit.close);
        await cubit.restore();

        await cubit.logout();

        expect(seen, [true]);
        expect(repository.sessionToRestore, isNull);
      },
    );

    test('Security: an expired session also runs the sign-out steps', () async {
      var stops = 0;
      final cubit = AuthCubit(
        FakeAuthRepository(sessionToRestore: _juan),
        AuthHooks(signingOut: {'push': () async => stops++}),
      );
      addTearDown(cubit.close);
      await cubit.restore();

      await cubit.sessionExpired();

      expect(stops, 1);
      expect(cubit.state, const AuthUnauthenticated(expired: true));
    });

    test('Success: pendingSyncCount reports the hook, 0 on error', () async {
      final ok = AuthCubit(
        FakeAuthRepository(),
        AuthHooks(pendingWork: () async => 3),
      );
      final broken = AuthCubit(
        FakeAuthRepository(),
        AuthHooks(pendingWork: () async => throw StateError('hive')),
      );
      addTearDown(ok.close);
      addTearDown(broken.close);

      expect(await ok.pendingSyncCount(), 3);
      expect(await broken.pendingSyncCount(), 0);
    });
  });
}

void _pinTests() {
  group('AuthCubit.verifyPin', () {
    test('Success: a right PIN unlocks without emitting any state', () async {
      final repository = FakeAuthRepository(sessionToRestore: _juan);
      final cubit = AuthCubit(repository);
      addTearDown(cubit.close);
      await cubit.restore();
      final emitted = <AuthState>[];
      final subscription = cubit.stream.listen(emitted.add);

      final check = await cubit.verifyPin('123456');
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();

      expect(check, PinCheck.valid);
      expect(emitted, isEmpty);
      expect(cubit.state, const AuthAuthenticated(_juan));
    });

    test('Failure: a wrong PIN is invalid and the session stays', () async {
      final cubit = AuthCubit(
        FakeAuthRepository(
          sessionToRestore: _juan,
          loginError: const AuthenticationFailure('Invalid credentials'),
        ),
      );
      addTearDown(cubit.close);
      await cubit.restore();

      expect(await cubit.verifyPin('000000'), PinCheck.invalid);
      expect(cubit.state, isA<AuthAuthenticated>());
    });

    test('Failure: an unreachable backend is unavailable, not wrong', () async {
      final cubit = AuthCubit(
        FakeAuthRepository(
          sessionToRestore: _juan,
          loginError: const NetworkFailure('offline'),
        ),
      );
      addTearDown(cubit.close);
      await cubit.restore();

      final check = await cubit.verifyPin('123456');

      expect(check.status, PinCheckStatus.unavailable);
    });

    test('Security: without a session no PIN is ever accepted', () async {
      final repository = FakeAuthRepository();
      final cubit = AuthCubit(repository);
      addTearDown(cubit.close);

      expect(await cubit.verifyPin('123456'), PinCheck.invalid);
      expect(repository.verifiedPins, isEmpty);
    });
  });

  group('unexpected errors', () {
    test('Failure: a broken login or restore is reported', () async {
      final errors = recordCubitErrors();
      final cubit = AuthCubit(_BrokenAuthRepository());

      await cubit.restore();
      expect(cubit.state, isA<AuthUnauthenticated>());
      await cubit.login('juan', '123456');
      expect(cubit.state, isA<AuthFailure>());

      expect(errors, hasLength(2));
    });

    test('Failure: an unreadable queue is reported before logout', () async {
      final errors = recordCubitErrors();
      final broken = StateError('hive');
      final cubit = AuthCubit(
        FakeAuthRepository(),
        AuthHooks(pendingWork: () async => throw broken),
      );

      expect(await cubit.pendingSyncCount(), 0);
      expect(errors, [broken]);
    });

    test('Security: a wrong PIN is not an app error', () async {
      final errors = recordCubitErrors();
      final cubit = AuthCubit(
        FakeAuthRepository(loginError: const AuthenticationFailure('Invalid')),
      );

      await cubit.login('juan', '000000');

      expect(errors, isEmpty);
    });
  });
}
