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

  Future<FareQuote> validate(String key) => repository.addValidation(
    merchantId: 1,
    sessionId: 3,
    idempotencyKey: key,
  );

  test('Success: the key of the caller reaches the data source', () async {
    final quote = await validate('key-1');

    expect(quote.amountDue, 9000);
    expect(remote.keys, ['key-1']);
  });

  test('Failure: an error keeps no state between attempts', () async {
    remote.nextError = const NetworkFailure('timeout');

    await expectLater(validate('key-1'), throwsA(isA<NetworkFailure>()));
    await validate('key-1');
    await validate('key-2');

    expect(remote.keys, ['key-1', 'key-1', 'key-2']);
  });

  test('Security: a revoke does not alter the next key', () async {
    await validate('key-1');
    await repository.revokeValidation(validationId: 5, reason: 'error');
    await validate('key-2');

    expect(remote.keys, ['key-1', 'key-2']);
  });
}
