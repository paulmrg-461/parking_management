import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/lot/cached_lot_role.dart';
import 'package:parking_management/core/lot/lot_context.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/lots/application/effective_role.dart';
import 'package:parking_management/features/lots/application/effective_role_cubit.dart';
import 'package:parking_management/features/lots/application/lots_cubit.dart';

import '../../../helpers/app_harness.dart' show sessionFor;
import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_key_value_store.dart';
import '../../../helpers/fake_lots_repository.dart';

const _user = User(
  id: 7,
  username: 'Ana',
  displayName: 'Ana',
  role: UserRole.admin,
);

void main() {
  group('effectiveRole', () {
    test('Success: the active lot role decides for a lot member', () {
      expect(effectiveRole(_user, 'admin'), UserRole.admin);
      expect(effectiveRole(_user, 'operator'), UserRole.operator);
    });

    test('Failure: no active lot role is the least privilege', () {
      expect(effectiveRole(_user, null), UserRole.operator);
      expect(effectiveRole(_user, 'owner'), UserRole.operator);
    });

    test('Security: the global users.role grants nothing by itself', () {
      // users.role = admin, operator in this lot: operator.
      expect(effectiveRole(_user, 'operator'), UserRole.operator);
      const platform = User(
        username: 'root',
        displayName: 'Root',
        role: UserRole.operator,
        isPlatformAdmin: true,
      );
      expect(effectiveRole(platform, null), UserRole.admin);
      expect(effectiveRole(platform, 'operator'), UserRole.admin);
    });
  });

  group('withEffectiveRole', () {
    test('Success: replaces only the role of a signed-in session', () {
      final auth = AuthAuthenticated(sessionFor(UserRole.admin));

      final view = withEffectiveRole(auth, UserRole.operator);

      final user = (view as AuthAuthenticated).session.user;
      expect(user.role, UserRole.operator);
      expect(user.username, 'juan');
      expect(view.session.token, auth.session.token);
    });

    test('Failure: signed-out states pass through untouched', () {
      const auth = AuthUnauthenticated();
      expect(withEffectiveRole(auth, UserRole.admin), same(auth));
    });
  });

  group('LotContext role cache', () {
    late FakeKeyValueStore store;
    late LotContext context;

    setUp(() {
      store = FakeKeyValueStore();
      context = LotContext(store, LotSession());
    });

    test('Success: the role comes back for the same user and lot', () async {
      await context.select(3);
      await context.rememberRole(
        const CachedLotRole(userKey: 'ana', lotId: 3, role: 'admin'),
      );

      expect(context.restoreRole('ana'), 'admin');
    });

    test('Failure: a corrupt entry is ignored', () async {
      await context.select(3);
      await store.put(LotContext.box, 'active_lot_role', 'admin');

      expect(context.restoreRole('ana'), isNull);
    });

    test('Security: an entry for another lot is not applied', () async {
      await context.rememberRole(
        const CachedLotRole(userKey: 'ana', lotId: 3, role: 'admin'),
      );
      await context.select(4);

      expect(context.restoreRole('ana'), isNull);
    });
  });

  group('EffectiveRoleCubit', () {
    late FakeLotsRepository repository;
    late FakeKeyValueStore store;
    late LotContext context;
    late LotsCubit lots;
    late AuthCubit auth;

    Future<EffectiveRoleCubit> build({
      UserRole role = UserRole.admin,
      bool platformAdmin = false,
    }) async {
      auth = AuthCubit(
        FakeAuthRepository(
          sessionToRestore: sessionFor(role, platformAdmin: platformAdmin),
        ),
      );
      await auth.restore();
      final cubit = EffectiveRoleCubit(auth, lots, context);
      addTearDown(() async {
        await cubit.close();
        await auth.close();
      });
      return cubit;
    }

    setUp(() {
      repository = FakeLotsRepository([
        sampleLot(role: 'admin'),
        sampleLot(id: 2, code: 'N2', name: 'North', role: 'operator'),
      ]);
      store = FakeKeyValueStore();
      context = LotContext(store, LotSession());
      lots = LotsCubit(repository, context);
    });

    tearDown(() => lots.close());

    test(
      'Success: admin in lot 1, operator after switching to lot 2',
      () async {
        final cubit = await build();
        await lots.load();
        await pumpEventQueue();
        expect(cubit.state, UserRole.admin);

        await lots.select(2);
        await pumpEventQueue();

        expect(cubit.state, UserRole.operator);
        expect(cubit.resolve(), UserRole.operator);
      },
    );

    test('Success: a platform admin is admin in every lot', () async {
      final cubit = await build(role: UserRole.operator, platformAdmin: true);
      await lots.load();
      await lots.select(2);
      await pumpEventQueue();

      expect(cubit.state, UserRole.admin);
    });

    test(
      'Success: offline cold start reuses the cached role of the lot',
      () async {
        // A first online run remembers the role with the selection.
        final first = await build();
        await lots.load();
        await pumpEventQueue();
        await first.close();

        // Cold start without network: the lots never load.
        repository.error = const NetworkFailure();
        final offline = LotsCubit(repository, context);
        addTearDown(offline.close);
        await offline.load();
        final cubit = EffectiveRoleCubit(auth, offline, context);
        addTearDown(cubit.close);

        expect(offline.state, isA<LotsFailure>());
        expect(cubit.state, UserRole.admin);
      },
    );

    test('Failure: before the lots load the role is operator', () async {
      final cubit = await build();

      expect(lots.state, isA<LotsInitial>());
      expect(cubit.state, UserRole.operator);
    });

    test('Failure: no memberships means operator', () async {
      repository.lots = [];
      final cubit = await build();
      await lots.load();
      await pumpEventQueue();

      expect(cubit.state, UserRole.operator);
    });

    test(
      'Security: another user never inherits the cached admin role',
      () async {
        await store.put(
          LotContext.box,
          'active_lot_role',
          const CachedLotRole(
            userKey: 'someone',
            lotId: 1,
            role: 'admin',
          ).toJson(),
        );
        await store.put(LotContext.box, 'active_lot_id', 1);
        repository.error = const NetworkFailure();
        final cubit = await build();
        await lots.load();
        await pumpEventQueue();

        expect(cubit.state, UserRole.operator);
      },
    );

    test('Security: signing out drops back to operator', () async {
      final cubit = await build();
      await lots.load();
      await pumpEventQueue();
      expect(cubit.state, UserRole.admin);

      await auth.logout();
      await pumpEventQueue();

      expect(cubit.state, UserRole.operator);
    });
  });
}
