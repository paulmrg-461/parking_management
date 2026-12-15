import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/shifts/infrastructure/shift_remote_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _shift = {
  'id': 7,
  'operator_id': 1,
  'opened_at': '2026-12-01T13:00:00.000Z',
  'closed_at': null,
  'opening_float': 10000,
  'counted_cash': null,
  'expected_cash': 15000,
  'difference': null,
  'notes': null,
  'session_count': 0,
  'revenue': 0,
  'cash_sales': 0,
  'discounts': 0,
  'withdrawals': 0,
  'deposits': 5000,
};

({SupabaseShiftRemoteDataSource remote, List<http.Request> sent}) _harness({
  int status = 200,
  Object? body = _shift,
}) {
  final sent = <http.Request>[];
  final client = SupabaseClient(
    'http://localhost:8000',
    'anon',
    httpClient: MockClient((request) async {
      sent.add(request);
      return http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
  return (remote: SupabaseShiftRemoteDataSource(client), sent: sent);
}

Map<String, dynamic> _params(http.Request request) =>
    jsonDecode(request.body) as Map<String, dynamic>;

String _rpcName(http.Request request) => request.url.path.split('/rpc/').last;

void main() {
  test('Success: a movement sends its idempotency key', () async {
    final harness = _harness();

    final shift = await harness.remote.addMovement(
      type: 'deposit',
      amount: 5000,
      reason: 'cambio',
      idempotencyKey: 'key-1',
    );

    expect(shift.deposits, 5000);
    expect(_rpcName(harness.sent.single), 'add_cash_movement');
    expect(_params(harness.sent.single), {
      'p_type': 'deposit',
      'p_amount': 5000,
      'p_reason': 'cambio',
      'p_idempotency_key': 'key-1',
    });
  });

  test('Success: close and adjust send their idempotency keys', () async {
    var harness = _harness();
    await harness.remote.close(countedCash: 15000, idempotencyKey: 'key-2');
    expect(_rpcName(harness.sent.single), 'close_shift');
    expect(_params(harness.sent.single)['p_idempotency_key'], 'key-2');

    harness = _harness();
    await harness.remote.adjust(
      shiftId: 7,
      countedCash: 14000,
      reason: 'conteo',
      idempotencyKey: 'key-3',
    );
    expect(_rpcName(harness.sent.single), 'adjust_shift');
    expect(_params(harness.sent.single)['p_idempotency_key'], 'key-3');
  });

  test('Failure: a reused key on another endpoint maps to a failure', () async {
    final harness = _harness(
      status: 400,
      body: {'code': 'P0001', 'message': 'IdempotencyKeyInUseError'},
    );

    await expectLater(
      harness.remote.addMovement(
        type: 'deposit',
        amount: 5000,
        reason: 'cambio',
        idempotencyKey: 'key-1',
      ),
      throwsA(isA<Failure>()),
    );
  });

  test('Success: open sends its idempotency key and the float', () async {
    final harness = _harness();

    await harness.remote.open(20000, idempotencyKey: 'key-open');

    expect(_rpcName(harness.sent.single), 'open_shift');
    expect(_params(harness.sent.single), {
      'p_opening_float': 20000,
      'p_idempotency_key': 'key-open',
    });
  });

  test('Security: a keyless open never sends an empty key', () async {
    final harness = _harness();

    await harness.remote.open(0);

    expect(_params(harness.sent.single), {'p_opening_float': 0});
  });

  test('Security: a keyless call never sends an empty key', () async {
    final harness = _harness();

    await harness.remote.close(countedCash: 0);

    expect(
      _params(harness.sent.single).containsKey('p_idempotency_key'),
      isFalse,
    );
  });
}
