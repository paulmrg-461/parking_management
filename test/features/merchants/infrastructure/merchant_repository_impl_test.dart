import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/fare/fare_quote.dart';
import 'package:parking_management/features/merchants/infrastructure/merchant_remote_data_source.dart';
import 'package:parking_management/features/merchants/infrastructure/merchant_repository_impl.dart';

final _quote = FareQuote.fromJson(const {
  'session_id': 3,
  'base_amount': 9000,
  'gross': 9000,
  'adjustments': [],
  'adjustments_total': 0,
  'discount_amount': 0,
  'amount_due': 9000,
});

class _FakeRemote implements MerchantRemoteDataSource {
  final List<String?> keys = [];
  Failure? nextError;

  @override
  Future<FareQuote> addValidation({
    required int merchantId,
    required int sessionId,
    String? idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    final error = nextError;
    nextError = null;
    if (error != null) {
      throw error;
    }
    return _quote;
  }

  @override
  Future<void> revokeValidation({
    required int validationId,
    required String reason,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeRemote remote;
  late MerchantRepositoryImpl repository;

  setUp(() {
    remote = _FakeRemote();
    repository = MerchantRepositoryImpl(remote);
  });

  test('Success: a retry after a timeout reuses the validation key', () async {
    remote.nextError = const NetworkFailure('timeout');

    await expectLater(
      repository.addValidation(merchantId: 1, sessionId: 3),
      throwsA(isA<NetworkFailure>()),
    );
    final quote = await repository.addValidation(merchantId: 1, sessionId: 3);

    expect(quote.amountDue, 9000);
    expect(remote.keys, hasLength(2));
    expect(remote.keys.first, isNotNull);
    expect(remote.keys.last, remote.keys.first);
  });

  test('Failure: another merchant or session is a new attempt', () async {
    remote.nextError = const NetworkFailure('timeout');

    await expectLater(
      repository.addValidation(merchantId: 1, sessionId: 3),
      throwsA(isA<NetworkFailure>()),
    );
    await repository.addValidation(merchantId: 2, sessionId: 3);
    await repository.addValidation(merchantId: 2, sessionId: 4);

    expect(remote.keys.toSet(), hasLength(3));
  });

  test('Security: a success or a revoke never replays an old key', () async {
    await repository.addValidation(merchantId: 1, sessionId: 3);
    await repository.addValidation(merchantId: 1, sessionId: 3);
    remote.nextError = const NetworkFailure('timeout');
    await expectLater(
      repository.addValidation(merchantId: 1, sessionId: 3),
      throwsA(isA<NetworkFailure>()),
    );
    await repository.revokeValidation(validationId: 5, reason: 'error');
    await repository.addValidation(merchantId: 1, sessionId: 3);

    expect(remote.keys.toSet(), hasLength(4));
  });
}
