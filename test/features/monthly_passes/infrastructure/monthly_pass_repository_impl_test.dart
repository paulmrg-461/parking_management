import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:parking_management/app/di/hive_registrar.g.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass_payment.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/pass_renewal_offer_summary.dart';
import 'package:parking_management/features/monthly_passes/infrastructure/monthly_pass_local_data_source.dart';
import 'package:parking_management/features/monthly_passes/infrastructure/monthly_pass_remote_data_source.dart';
import 'package:parking_management/features/monthly_passes/infrastructure/monthly_pass_repository_impl.dart';

MonthlyPass _pass(int id, {int vehicleId = 1}) => MonthlyPass(
  id: id,
  vehicleId: vehicleId,
  startDate: DateTime(2026, 1, 1),
  endDate: DateTime(2026, 1, 31),
  amount: 100000,
);

class _FakeRemote implements MonthlyPassRemoteDataSource {
  _FakeRemote({this.failWithNetwork = false});

  final bool failWithNetwork;
  int deleteCalls = 0;
  List<MonthlyPass> passes = [_pass(1)];

  @override
  Future<List<MonthlyPass>> list({int? vehicleId}) async {
    if (failWithNetwork) {
      throw const NetworkFailure('offline');
    }
    return [
      for (final pass in passes)
        if (vehicleId == null || pass.vehicleId == vehicleId) pass,
    ];
  }

  @override
  Future<MonthlyPass> create(Map<String, dynamic> payload) async {
    throw UnimplementedError();
  }

  @override
  Future<MonthlyPass> update(int id, Map<String, dynamic> payload) async {
    throw UnimplementedError();
  }

  @override
  Future<void> delete(int id) async {
    deleteCalls++;
  }

  @override
  Future<List<MonthlyPassPayment>> pendingPayments() async => const [];

  String? lastPaymentKey;

  @override
  Future<MonthlyPassPayment> registerPayment(
    int id,
    String method, {
    String? idempotencyKey,
  }) async {
    lastPaymentKey = idempotencyKey;
    return MonthlyPassPayment(
      id: id,
      monthlyPassId: 1,
      vehicleId: 1,
      plate: 'ABC123',
      startDate: DateTime(2026, 1, 1),
      endDate: DateTime(2026, 1, 31),
      amount: 100000,
      paymentMethod: method,
      status: 'paid',
      dueDate: DateTime(2026, 1, 1),
    );
  }

  Failure? linkError;

  @override
  Future<List<PassRenewalOfferSummary>> renewalOffers() async {
    if (failWithNetwork) {
      throw const NetworkFailure('offline');
    }
    return const [PassRenewalOfferSummary(monthlyPassId: 1, status: 'open')];
  }

  @override
  Future<bool> sendRenewalLink(int passId) async {
    if (failWithNetwork) {
      throw const NetworkFailure('offline');
    }
    final error = linkError;
    if (error != null) {
      throw error;
    }
    return true;
  }
}

/// Every call fails, like a full disk or a damaged file.
class _BrokenLocal implements MonthlyPassLocalDataSource {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw HiveError('No space left on device');
}

/// The operator changes to another lot while the server answers.
class _LotChangesRemote extends _FakeRemote {
  _LotChangesRemote(this._lots);

  final LotSession _lots;

  @override
  Future<List<MonthlyPass>> list({int? vehicleId}) async {
    _lots.select(2);
    return passes;
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() {
    Hive.registerAdapters();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('monthly_pass_repo_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  MonthlyPassRepositoryImpl repository(_FakeRemote remote) =>
      MonthlyPassRepositoryImpl(
        remote,
        HiveMonthlyPassLocalDataSource(LotSession()),
        LotSession(),
      );

  test('Success: list returns remote monthly passes and caches them', () async {
    final result = await repository(_FakeRemote()).list();

    expect(result.single.amount, 100000);
  });

  test(
    'Failure: list falls back to the local cache on network failure',
    () async {
      final local = HiveMonthlyPassLocalDataSource(LotSession());
      await MonthlyPassRepositoryImpl(
        _FakeRemote(),
        local,
        LotSession(),
      ).list();

      final offline = MonthlyPassRepositoryImpl(
        _FakeRemote(failWithNetwork: true),
        local,
        LotSession(),
      );

      expect((await offline.list()).single.amount, 100000);
    },
  );

  test('Security: list with no cached data and no network returns empty, never throws', () async {
    final repo = MonthlyPassRepositoryImpl(
      _FakeRemote(failWithNetwork: true),
      HiveMonthlyPassLocalDataSource(LotSession()),
      LotSession(),
    );

    expect(await repo.list(), isEmpty);
  });

  test('Failure: a device that cannot store the copy still lists', () async {
    MonthlyPassRepositoryImpl on(_FakeRemote remote) =>
        MonthlyPassRepositoryImpl(remote, _BrokenLocal(), LotSession());

    expect(await on(_FakeRemote()).list(), hasLength(1));
    await expectLater(
      on(_FakeRemote(failWithNetwork: true)).list(),
      throwsA(isA<NetworkFailure>()),
    );
  });

  test('Security: a late answer is not kept for another lot', () async {
    final lots = LotSession()..select(1);
    final local = HiveMonthlyPassLocalDataSource(lots);

    await MonthlyPassRepositoryImpl(
      _LotChangesRemote(lots),
      local,
      lots,
    ).list();

    expect(await local.readAll(), isEmpty);
  });

  group('vehicle filter', () {
    late HiveMonthlyPassLocalDataSource local;
    late _FakeRemote remote;

    setUp(() async {
      local = HiveMonthlyPassLocalDataSource(LotSession());
      remote = _FakeRemote()..passes = [_pass(1), _pass(2, vehicleId: 2)];
      await MonthlyPassRepositoryImpl(remote, local, LotSession()).list();
    });

    Future<List<int?>> cachedIds() async =>
        (await local.readAll()).map((pass) => pass.id).toList();

    test(
      'Success: a filtered online read leaves the cache as it was',
      () async {
        final repo = MonthlyPassRepositoryImpl(remote, local, LotSession());

        final result = await repo.list(vehicleId: 2);

        expect(result.map((pass) => pass.id), [2]);
        expect(await cachedIds(), unorderedEquals([1, 2]));
      },
    );

    test('Failure: a filtered offline read keeps its filter', () async {
      final offline = MonthlyPassRepositoryImpl(
        _FakeRemote(failWithNetwork: true),
        local,
        LotSession(),
      );

      final result = await offline.list(vehicleId: 2);

      expect(result.map((pass) => pass.id), [2]);
      expect(await offline.list(vehicleId: 9), isEmpty);
    });

    test('Success: an unfiltered read still drops deleted passes', () async {
      remote.passes = [_pass(2, vehicleId: 2)];

      await MonthlyPassRepositoryImpl(remote, local, LotSession()).list();

      expect(await cachedIds(), [2]);
    });
  });

  test('delete calls the remote data source', () async {
    final remote = _FakeRemote();
    final repo = repository(remote);

    await repo.delete(1);

    expect(remote.deleteCalls, 1);
  });

  test(
    'Success: renewalOffers returns [] offline and never fails the list',
    () async {
      final repository = MonthlyPassRepositoryImpl(
        _FakeRemote(failWithNetwork: true),
        HiveMonthlyPassLocalDataSource(LotSession()),
        LotSession(),
      );

      expect(await repository.renewalOffers(), isEmpty);
    },
  );

  test('Failure: sendRenewalLink offline throws NetworkFailure', () async {
    final repository = MonthlyPassRepositoryImpl(
      _FakeRemote(failWithNetwork: true),
      HiveMonthlyPassLocalDataSource(LotSession()),
      LotSession(),
    );

    await expectLater(
      repository.sendRenewalLink(1),
      throwsA(isA<NetworkFailure>()),
    );
  });

  test('Failure: sendRenewalLink maps the missing owner phone', () async {
    final remote = _FakeRemote()
      ..linkError = const ValidationFailure(
        'MissingOwnerPhoneError',
        'MissingOwnerPhoneError',
      );
    final repository = MonthlyPassRepositoryImpl(
      remote,
      HiveMonthlyPassLocalDataSource(LotSession()),
      LotSession(),
    );

    await expectLater(
      repository.sendRenewalLink(1),
      throwsA(
        isA<ValidationFailure>().having(
          (failure) => failure.code,
          'code',
          'MissingOwnerPhoneError',
        ),
      ),
    );
  });

  test('Success: sendRenewalLink reports the queue result', () async {
    final repository = MonthlyPassRepositoryImpl(
      _FakeRemote(),
      HiveMonthlyPassLocalDataSource(LotSession()),
      LotSession(),
    );

    expect(await repository.sendRenewalLink(1), isTrue);
  });

  test('Success: registerPayment forwards the idempotency key', () async {
    final remote = _FakeRemote();

    final payment = await repository(remote)
        .registerPayment(7, 'card', idempotencyKey: 'pay-key-1');

    expect(payment.status, 'paid');
    expect(remote.lastPaymentKey, 'pay-key-1');
  });
}
