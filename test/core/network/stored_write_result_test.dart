import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/features/check_in/infrastructure/supabase_stored_check_ins.dart';
import 'package:parking_management/features/monthly_passes/infrastructure/supabase_stored_pass_payments.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/fake_sync_outbox.dart';

Map<String, Object?> _stay(String plate) => {
  'id': 9,
  'plate': plate,
  'status': 'open',
  'entry_time': '2026-01-01T10:00:00Z',
  'photo_count': 2,
  'left_keys': true,
  'spot_code': 'A1',
};

const _payment = {
  'id': 7,
  'monthly_pass_id': 1,
  'plate': 'ABC123',
  'amount': 90000,
  'payment_method': 'cash',
  'status': 'paid',
};

void main() {
  /// What the server answers per key; null for the rest.
  late Map<String, Object?> stored;
  late List<String> asked;
  late int status;
  late FakeSyncOutbox outbox;

  SupabaseClient client() => SupabaseClient(
    'http://supabase.test',
    'anon',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      expect(request.url.pathSegments.last, 'stored_write_result');
      final key = (jsonDecode(request.body) as Map)['p_key'] as String;
      asked.add(key);
      return http.Response(
        jsonEncode(
          status == 200 ? stored[key] : {'code': 'PGRST202', 'message': 'no'},
        ),
        status,
        request: request,
        headers: {'content-type': 'application/json'},
      );
    }),
  );

  setUp(() {
    stored = {};
    asked = [];
    status = 200;
    outbox = FakeSyncOutbox();
  });

  group('check-ins', () {
    Future<void> queue(String key, {int lotId = 1}) => outbox.enqueue(
      PendingMutation(
        entityType: MutationEntity.checkIn,
        operation: MutationOperation.create,
        entityId: null,
        payloadJson: jsonEncode({
          'plate': 'ABC123',
          'lot_id': lotId,
          'left_keys': false,
          'client_ref': key,
        }),
        enqueuedAt: DateTime.now(),
      ),
    );

    Future<Object?> find([List<String> keys = const ['new', 'old']]) =>
        SupabaseStoredCheckIns(
          client(),
          outbox,
        ).find(plate: 'ABC123', lotId: 1, heldKeys: keys);

    test('Success: the stay stored under a held key', () async {
      stored['old'] = _stay('ABC123');

      final stay = await SupabaseStoredCheckIns(
        client(),
        outbox,
      ).find(plate: 'ABC123', lotId: 1, heldKeys: ['new', 'old']);

      expect(stay?.id, 9);
      expect(stay?.leftKeys, isTrue);
      expect(stay?.spotCode, 'A1');
      expect(asked, ['new', 'old']);
    });

    test('Success: the one of a queued entry whose answer was lost', () async {
      await queue('queued');
      stored['queued'] = _stay('ABC123');

      expect(await find(const []), isNotNull);
    });

    test('Failure: nothing stored', () async {
      expect(await find(), isNull);
    });

    test('Failure: an older server without the function is an error', () {
      status = 404;
      expect(find(), throwsA(isA<PostgrestException>()));
    });

    test(
      'Security: another plate or a queue of another lot is no match',
      () async {
        await queue('elsewhere', lotId: 2);
        stored
          ..['old'] = _stay('XYZ789')
          ..['elsewhere'] = _stay('ABC123');

        expect(await find(), isNull);
        expect(asked, isNot(contains('elsewhere')));
      },
    );
  });

  group('pass payments', () {
    test('Success: method and amount as stored', () async {
      stored['old'] = _payment;

      final payment = await SupabaseStoredPassPayments(client())
          .find(7, ['new', 'old']);

      expect(payment?.amount, 90000);
      expect(payment?.paymentMethod, 'cash');
    });

    test('Security: another payment is no match', () async {
      stored['old'] = _payment;

      expect(
        await SupabaseStoredPassPayments(client()).find(8, ['old']),
        isNull,
      );
    });
  });
}
