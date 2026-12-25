import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/pass_receipt.dart';
import 'package:parking_management/features/monthly_passes/domain/repositories/pass_receipts.dart';
import 'package:parking_management/features/monthly_passes/infrastructure/supabase_pass_receipts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _row = {
  'payment_id': 7,
  'plate': 'ABC123',
  'amount': 90000,
  'payment_method': 'online',
  'paid_at_local': '2026-03-08T02:30:00',
  'due_date': '2026-01-01',
  'period_start': '2026-01-01',
  'period_end': '2026-01-31',
  'registered_by': null,
  'voided': true,
};

void main() {
  Future<PassReceipt?> find(Object? body, {int status = 200}) =>
      SupabasePassReceipts(
        SupabaseClient(
          'http://supabase.test',
          'anon',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            expect(request.url.pathSegments.last, 'pass_payment_receipt');
            expect(jsonDecode(request.body), {'p_monthly_pass_id': 3});
            return http.Response(
              jsonEncode(body),
              status,
              request: request,
              headers: {'content-type': 'application/json'},
            );
          }),
        ),
      ).find(3);

  Matcher failsWith(String code) =>
      throwsA(isA<ValidationFailure>().having((f) => f.code, 'code', code));

  test('Success: keeps the wall clock of the lot and the void', () async {
    final receipt = (await find(_row))!;

    expect(receipt.paymentId, 7);
    // 02:30 does not exist that day in many zones: it must not be converted.
    expect(receipt.paidAt, DateTime.utc(2026, 3, 8, 2, 30));
    expect(receipt.period?.end, DateTime(2026, 1, 31));
    expect(receipt.registeredBy, isNull);
    expect(receipt.voided, isTrue);
  });

  test('Success: an unknown period stays unknown', () async {
    final receipt = await find({
      ..._row,
      'period_start': null,
      'period_end': null,
    });

    expect(receipt?.period, isNull);
    expect(receipt?.dueDate, DateTime(2026, 1, 1));
  });

  test('Failure: a pass without a payment has no receipt', () async {
    expect(await find(null), isNull);
  });

  test('Failure: an older server says what is missing', () {
    expect(
      find({'code': 'PGRST202', 'message': 'no function'}, status: 404),
      failsWith(PassReceipts.unavailableCode),
    );
  });

  test('Security: a refusal is told as such', () {
    expect(
      find({'code': 'P0001', 'message': 'AdminRequiredError'}, status: 400),
      failsWith('AdminRequiredError'),
    );
  });
}
