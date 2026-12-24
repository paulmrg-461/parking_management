import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/merchants/application/merchant_settlement_cubit.dart';
import 'package:parking_management/features/merchants/application/merchant_validation_cubit.dart';
import 'package:parking_management/features/merchants/application/merchants_cubit.dart';
import 'package:parking_management/features/merchants/domain/entities/merchant.dart';
import 'package:parking_management/features/merchants/domain/entities/merchant_settlement.dart';
import 'package:parking_management/features/merchants/domain/entities/merchant_validation_result.dart';

import '../../../helpers/fake_merchant_repository.dart';
import '../../../helpers/gate.dart';

const _draft = MerchantDraft(
  name: 'Panaderia',
  kind: MerchantBenefitKind.percentage,
  value: 20,
);

class _GatedRepository extends FakeMerchantRepository {
  final reads = Gate();
  final writes = Gate();
  final settlements = Gate();
  int saveCalls = 0;

  @override
  Future<List<Merchant>> list() async {
    final rows = await super.list();
    await reads.pass();
    return rows;
  }

  @override
  Future<({Merchant merchant, MerchantCredentials? credentials})> save(
    MerchantDraft draft,
  ) async {
    saveCalls++;
    await writes.pass();
    return super.save(draft);
  }

  @override
  Future<int> savePolicy(int maxPerSession) async {
    await writes.pass();
    return super.savePolicy(maxPerSession);
  }

  @override
  Future<MerchantSettlement> settlement({
    required DateTime start,
    required DateTime end,
  }) async {
    await settlements.pass();
    return super.settlement(start: start, end: end);
  }
}

class _GatedPublicRepository extends FakePublicMerchantRepository {
  _GatedPublicRepository() : super(portalResult: samplePortal);

  final writes = Gate();
  int validateCalls = 0;

  @override
  Future<MerchantValidationResult> validate({
    required String token,
    required String pin,
    required String plate,
  }) async {
    validateCalls++;
    await writes.pass();
    return super.validate(token: token, pin: pin, plate: plate);
  }
}

void main() {
  late _GatedRepository repository;
  late MerchantsCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = MerchantsCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  MerchantsLoaded loaded() => cubit.state as MerchantsLoaded;

  test('Security: a double tap creates one merchant', () async {
    repository.writes.hold();
    final first = cubit.save(_draft);
    final second = cubit.save(_draft);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.saveCalls, 1);
  });

  test('Failure: committed changes are listed without the refresh', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.save(_draft);
    expect(loaded().merchants.map((item) => item.id), [1, 9]);

    await cubit.delete(1);
    expect(loaded().merchants.map((item) => item.id), [9]);
  });

  test(
    'Security: dismissed credentials never come back with a write',
    () async {
      await cubit.resetCredentials(1);
      expect(loaded().justCreated, isNotNull);
      repository.writes.hold();
      final saving = cubit.savePolicy(3);
      cubit.dismissCredentials();
      await pumpEventQueue();
      repository.writes.release();
      await saving;

      expect(loaded().justCreated, isNull);
      expect(loaded().maxPerSession, 3);
    },
  );

  test('Failure: a refresh older than a delete never brings it back', () async {
    repository.reads.hold();
    final saving = cubit.save(_draft);
    await pumpEventQueue();
    final deleting = cubit.delete(1);
    await pumpEventQueue();
    repository.reads.release(1);
    await deleting;
    repository.reads.release();
    await saving;

    expect(loaded().merchants.map((item) => item.id), [9]);
  });

  test(
    'Failure: a slow older settlement never replaces the newer range',
    () async {
      final settlement = MerchantSettlementCubit(repository);
      addTearDown(settlement.close);
      repository.settlements.hold();
      final older = settlement.load(
        start: DateTime(2026, 10),
        end: DateTime(2026, 10, 31),
      );
      final newer = settlement.load(
        start: DateTime(2026, 11),
        end: DateTime(2026, 11, 30),
      );
      await pumpEventQueue();
      repository.settlements.release(1);
      await newer;
      repository.settlements.release();
      await older;

      final state = settlement.state as MerchantSettlementLoaded;
      expect(state.settlement.from, DateTime(2026, 11));
    },
  );

  test('Security: a double tap validates the plate once', () async {
    final public = _GatedPublicRepository();
    final validation = MerchantValidationCubit(public);
    addTearDown(validation.close);
    await validation.load('token');
    public.writes.hold();
    final first = validation.submit(pin: '123456', plate: 'ABC123');
    final second = validation.submit(pin: '123456', plate: 'ABC123');
    await pumpEventQueue();
    while (public.writes.waiting > 0) {
      public.writes.release();
    }
    await Future.wait([first, second]);

    expect(public.validateCalls, 1);
    expect(validation.state, isA<MerchantValidationDone>());
  });
}
