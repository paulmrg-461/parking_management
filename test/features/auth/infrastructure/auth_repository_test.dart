import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:parking_management/app/di/hive_registrar.g.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/auth/domain/entities/pin_check.dart';
import 'package:parking_management/features/auth/domain/entities/auth_session.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/auth/infrastructure/auth_local_data_source.dart';
import 'package:parking_management/features/auth/infrastructure/auth_remote_data_source.dart';
import 'package:parking_management/features/auth/infrastructure/auth_repository_impl.dart';
import 'package:parking_management/features/auth/infrastructure/local_pin_verifier.dart';
import 'package:parking_management/features/auth/infrastructure/pin_hasher.dart';

import '../../../helpers/fake_token_store.dart';

class _FakeRemote implements AuthRemoteDataSource {
  _FakeRemote(this._session);

  final AuthSession _session;

  /// Thrown by the next logins (offline, wrong PIN…).
  Object? error;

  @override
  Future<AuthSession> login(String username, String pin) async {
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return _session;
  }
}

class _MemoryPinStore implements PinVerifierStore {
  String? value;
  int writes = 0;

  /// When set, writes wait for it (simulates slow hashing/storage).
  Completer<void>? gate;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    await gate?.future;
    writes++;
    this.value = value;
  }

  @override
  Future<void> delete() async => value = null;
}

AuthSession _session() => const AuthSession(
  user: User(
    id: 1,
    username: 'juan',
    displayName: 'Juan',
    role: UserRole.admin,
  ),
  token: 'token-1',
);

void main() {
  late Directory tempDir;

  setUpAll(() {
    Hive.registerAdapters();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('auth_repo_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  late FakeTokenStore tokens;

  AuthRepositoryImpl repository() {
    tokens = FakeTokenStore();
    return AuthRepositoryImpl(
      _FakeRemote(_session()),
      HiveAuthLocalDataSource(tokens),
    );
  }

  test('login persists the session and restore reads it back', () async {
    final repo = repository();

    await repo.login('juan', '1234');

    expect(await repo.restoreSession(), _session());
  });

  test('restore returns null when no session was stored', () async {
    final repo = repository();

    expect(await repo.restoreSession(), isNull);
  });

  test('logout clears the persisted session', () async {
    final repo = repository();

    await repo.login('juan', '1234');
    await repo.logout();

    expect(await repo.restoreSession(), isNull);
    expect(tokens.token, isNull);
  });

  test(
    'Security: the token lives in secure storage, never in the Hive profile',
    () async {
      final repo = repository();

      await repo.login('juan', '1234');

      final hiveSession = Hive.box<AuthSession>('auth').get('session');
      expect(hiveSession, isNotNull);
      expect(hiveSession!.user.username, 'juan');
      expect(hiveSession.token, isEmpty);
      expect(tokens.token, 'token-1');
      expect(await repo.restoreSession(), _session());
    },
  );

  test(
    'Security: a legacy plaintext token in Hive is discarded on read',
    () async {
      await Hive.openBox<AuthSession>('auth');
      await Hive.box<AuthSession>('auth').put(
        'session',
        const AuthSession(
          user: User(
            id: 1,
            username: 'juan',
            displayName: 'Juan',
            role: UserRole.admin,
          ),
          token: 'plaintext-legacy-token',
        ),
      );
      tokens = FakeTokenStore();
      final repo = AuthRepositoryImpl(
        _FakeRemote(_session()),
        HiveAuthLocalDataSource(tokens),
      );

      expect(await repo.restoreSession(), isNull);

      expect(Hive.box<AuthSession>('auth').get('session'), isNull);
    },
  );

  group('verifyPin (lock screen)', () {
    late _FakeRemote remote;
    late _MemoryPinStore pinStore;
    late AuthRepositoryImpl repo;

    setUp(() {
      tokens = FakeTokenStore();
      remote = _FakeRemote(_session());
      pinStore = _MemoryPinStore();
      repo = AuthRepositoryImpl(
        remote,
        HiveAuthLocalDataSource(tokens),
        pins: LocalPinVerifier(pinStore, const PinHasher(iterations: 100)),
      );
    });

    test('Success: online, the backend accepts the PIN', () async {
      expect(await repo.verifyPin('juan', '123456'), PinCheck.valid);
      await repo.pinWork;
      expect(pinStore.value, isNotNull, reason: 'verifier refreshed');
    });

    test('Success: login does not wait for the PIN verifier', () async {
      pinStore.gate = Completer<void>();

      await repo.login('juan', '123456').timeout(const Duration(seconds: 1));

      expect(pinStore.value, isNull, reason: 'still hashing in background');
      pinStore.gate!.complete();
      await repo.pinWork;
      expect(pinStore.value, isNotNull);
    });

    test('Success: an online unlock keeps the stored verifier', () async {
      await repo.login('juan', '123456');
      await repo.pinWork;
      final writes = pinStore.writes;

      expect(await repo.verifyPin('juan', '123456'), PinCheck.valid);
      await repo.pinWork;

      expect(pinStore.writes, writes, reason: 'no re-hash on every unlock');
    });

    test('Security: sign-out waits for a pending verifier write, then '
        'forgets it', () async {
      pinStore.gate = Completer<void>();
      await repo.login('juan', '123456');

      final out = repo.logout();
      pinStore.gate!.complete();
      await out;

      expect(pinStore.value, isNull);
    });

    test(
      'Success: offline, the verifier from the last login unlocks',
      () async {
        await repo.login('juan', '123456');
        remote.error = const NetworkFailure('offline');

        expect(await repo.verifyPin('juan', '123456'), PinCheck.valid);
        expect(await repo.verifyPin('juan', '000000'), PinCheck.invalid);
      },
    );

    test(
      'Failure: offline with no verifier is unavailable, not wrong',
      () async {
        remote.error = const NetworkFailure('offline');

        final check = await repo.verifyPin('juan', '123456');

        expect(check.status, PinCheckStatus.unavailable);
        expect(check.failure, const NetworkFailure('offline'));
      },
    );

    test('Failure: a raw transport error falls back to the verifier', () async {
      await repo.login('juan', '123456');
      remote.error = const SocketException('no route');

      expect(await repo.verifyPin('juan', '123456'), PinCheck.valid);
    });

    test('Security: the backend rejecting the PIN is invalid even if a '
        'verifier exists', () async {
      await repo.login('juan', '123456');
      remote.error = const AuthenticationFailure('Invalid credentials');

      expect(await repo.verifyPin('juan', '123456'), PinCheck.invalid);
    });

    test('Security: sign-out forgets the verifier, even when the remote '
        'sign-out fails offline', () async {
      repo = AuthRepositoryImpl(
        remote,
        HiveAuthLocalDataSource(tokens),
        pins: LocalPinVerifier(pinStore, const PinHasher(iterations: 100)),
        signOut: () async => throw const NetworkFailure('offline'),
      );
      await repo.login('juan', '123456');

      await expectLater(repo.logout(), completes);

      expect(pinStore.value, isNull);
      expect(await repo.restoreSession(), isNull);
      expect(tokens.token, isNull);
    });
  });
}
