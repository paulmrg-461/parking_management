import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/app/lock/app_lock_gate.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/security/auto_lock_cubit.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/auth_session.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/fake_key_value_store.dart';
import '../../helpers/test_app.dart';

const _session = AuthSession(
  user: User(
    id: 1,
    username: 'juan',
    displayName: 'Juan',
    role: UserRole.operator,
  ),
  token: 'token',
);

Future<(AuthCubit, AutoLockCubit)> _pump(
  WidgetTester tester, {
  Failure? loginError,
  AuthHooks hooks = const AuthHooks(),
  AuthSession? session = _session,
  DateTime Function()? clock,
}) async {
  final auth = AuthCubit(
    FakeAuthRepository(sessionToRestore: session, loginError: loginError),
    hooks,
  );
  final lock = AutoLockCubit(
    FakeKeyValueStore(),
    clock: clock,
    defaultMinutes: 1,
  );
  addTearDown(auth.close);
  addTearDown(lock.close);
  await auth.restore();
  await tester.pumpWidget(
    testApp(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthCubit>.value(value: auth),
          BlocProvider<AutoLockCubit>.value(value: lock),
        ],
        child: AppLockGate(
          cubit: lock,
          child: const Scaffold(body: Text('app content')),
        ),
      ),
    ),
  );
  return (auth, lock);
}

void main() {
  testWidgets(
    'Success: the lock screen covers the app and the PIN unlocks it',
    (tester) async {
      final (auth, lock) = await _pump(tester);

      lock.lockNow();
      await tester.pumpAndSettle();
      expect(find.text('Sesión bloqueada'), findsOneWidget);
      expect(find.text('juan'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('lock_pin')), '123456');
      await tester.tap(find.byKey(const Key('lock_unlock')));
      await tester.pumpAndSettle();

      expect(find.text('Sesión bloqueada'), findsNothing);
      expect(find.text('app content'), findsOneWidget);
      expect(auth.state, isA<AuthAuthenticated>());
    },
  );

  testWidgets('Failure: a wrong PIN keeps the app locked', (tester) async {
    final (_, lock) = await _pump(
      tester,
      loginError: const AuthenticationFailure(
        'Invalid credentials',
        'InvalidCredentialsError',
      ),
    );
    lock.lockNow();
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('lock_pin')), '000000');
    await tester.tap(find.byKey(const Key('lock_unlock')));
    await tester.pumpAndSettle();

    expect(find.text('Sesión bloqueada'), findsOneWidget);
    expect(find.text('PIN incorrecto. Inténtalo de nuevo.'), findsOneWidget);
    expect(find.text('Intentos restantes: 4'), findsOneWidget);
  });

  testWidgets('Security: signing out from the lock screen releases the UI', (
    tester,
  ) async {
    final (auth, lock) = await _pump(tester);
    lock.lockNow();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cerrar sesión'));
    await tester.pumpAndSettle();

    expect(find.text('Sesión bloqueada'), findsNothing);
    expect(auth.state, isA<AuthUnauthenticated>());
  });

  testWidgets(
    'Success: unlocking never emits an auth state (the page underneath stays)',
    (tester) async {
      final (auth, lock) = await _pump(tester);
      final emitted = <AuthState>[];
      final subscription = auth.stream.listen(emitted.add);
      addTearDown(subscription.cancel);
      lock.lockNow();
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('lock_pin')), '123456');
      await tester.tap(find.byKey(const Key('lock_unlock')));
      await tester.pumpAndSettle();

      expect(emitted, isEmpty);
      expect(lock.state, isFalse);
    },
  );

  testWidgets(
    'Failure: an unreachable backend does not burn an attempt nor sign out',
    (tester) async {
      final (auth, lock) = await _pump(
        tester,
        loginError: const NetworkFailure('offline'),
      );
      lock.lockNow();
      await tester.pumpAndSettle();

      for (var i = 0; i < 6; i++) {
        await tester.enterText(find.byKey(const Key('lock_pin')), '123456');
        await tester.tap(find.byKey(const Key('lock_unlock')));
        await tester.pumpAndSettle();
      }

      expect(find.text('Intentos restantes: 5'), findsOneWidget);
      expect(auth.state, isA<AuthAuthenticated>());
      expect(find.text('Sesión bloqueada'), findsOneWidget);
    },
  );

  testWidgets(
    'Security: after sign-out and a new login the lock shows the NEW user',
    (tester) async {
      final (auth, lock) = await _pump(tester);
      await auth.logout();
      await tester.pumpAndSettle();
      await auth.login('ana', '654321');
      await tester.pumpAndSettle();

      lock.lockNow();
      await tester.pumpAndSettle();

      expect(find.text('ana'), findsOneWidget);
      expect(find.text('juan'), findsNothing);
    },
  );

  testWidgets('Security: the idle timer never locks without a session', (
    tester,
  ) async {
    var now = DateTime(2026, 1, 1, 12);
    final (_, lock) = await _pump(tester, session: null, clock: () => now);

    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 16));

    expect(lock.state, isFalse);
  });

  testWidgets('Success: with a session the idle timer does lock', (
    tester,
  ) async {
    var now = DateTime(2026, 1, 1, 12);
    final (_, lock) = await _pump(tester, clock: () => now);

    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 16));

    expect(lock.state, isTrue);
  });

  testWidgets(
    'Failure: signing out with unsynced changes asks first; cancel keeps the '
    'session',
    (tester) async {
      final (auth, lock) = await _pump(
        tester,
        hooks: AuthHooks(pendingWork: () async => 2),
      );
      lock.lockNow();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('logout_pending_sync')), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(auth.state, isA<AuthAuthenticated>());

      await tester.tap(find.text('Cerrar sesión'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('logout_pending_sync_confirm')));
      await tester.pumpAndSettle();
      expect(auth.state, isA<AuthUnauthenticated>());
    },
  );
}
