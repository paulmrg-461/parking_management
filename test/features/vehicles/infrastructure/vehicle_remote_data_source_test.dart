import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/vehicles/infrastructure/vehicle_remote_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _row = {
  'id': 7,
  'plate': 'ABC123',
  'category_id': 2,
  'color': 'blue',
  'brand': 'Renault',
  'owner_phone': null,
  'owner_name': null,
  'version': 4,
};

({SupabaseVehicleRemoteDataSource remote, List<http.Request> sent}) _harness({
  int status = 200,
  Object body = _row,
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
  return (remote: SupabaseVehicleRemoteDataSource(client), sent: sent);
}

/// Answers each request with the next `(status, body, headers)` of [answers].
({SupabaseVehicleRemoteDataSource remote, List<http.Request> sent}) _scripted(
  List<(int, Object, Map<String, String>)> answers,
) {
  final sent = <http.Request>[];
  final client = SupabaseClient(
    'http://localhost:8000',
    'anon',
    httpClient: MockClient((request) async {
      final (status, body, headers) = answers[sent.length];
      sent.add(request);
      return http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json', ...headers},
        request: request,
      );
    }),
  );
  return (remote: SupabaseVehicleRemoteDataSource(client), sent: sent);
}

const _missingFunction = {
  'code': 'PGRST202',
  'message': 'Could not find the function public.search_vehicles',
};

void main() {
  group('listPage', () {
    test('Success: search, paging and count go through the RPC', () async {
      final harness = _harness(
        body: {
          'total': 120,
          'items': [_row],
        },
      );

      final page = await harness.remote.listPage(
        limit: 50,
        offset: 100,
        query: ' 100%_a ',
      );

      expect(page.total, 120);
      expect(page.items.single.plate, 'ABC123');
      expect(page.items.single.version, 4);
      final request = harness.sent.single;
      expect(request.url.path, '/rest/v1/rpc/search_vehicles');
      // The server escapes the wildcards: the term travels as typed.
      expect(jsonDecode(request.body), {
        'p_query': '100%_a',
        'p_limit': 50,
        'p_offset': 100,
      });
    });

    test('Success: list() walks every page of the RPC', () async {
      Map<String, Object> page(int id) => {
        'total': 2,
        'items': [
          {..._row, 'id': id},
        ],
      };
      final harness = _scripted([
        (200, page(1), const {}),
        (200, page(2), const {}),
      ]);

      final vehicles = await harness.remote.list();

      expect([for (final vehicle in vehicles) vehicle.id], [1, 2]);
      expect(jsonDecode(harness.sent.last.body), containsPair('p_offset', 1));
    });

    test('Failure: a database without the RPC uses the table', () async {
      final harness = _scripted([
        (404, _missingFunction, const {}),
        (200, [_row], const {'content-range': '0-0/7'}),
      ]);

      final page = await harness.remote.listPage(
        limit: 50,
        offset: 0,
        query: 'abc',
      );

      expect(page.total, 7);
      expect(page.items.single.id, 7);
      final fallback = harness.sent.last.url;
      expect(fallback.path, '/rest/v1/vehicles');
      expect(fallback.queryParameters['or'], '(${vehicleSearchFilter('abc')})');
    });

    test('Security: a refused search is not retried on the table', () async {
      final harness = _harness(
        status: 400,
        body: {'code': 'P0001', 'message': 'LotRequiredError'},
      );

      await expectLater(
        harness.remote.listPage(limit: 50, offset: 0),
        throwsA(
          isA<Failure>().having(
            (failure) => failure.code,
            'code',
            'LotRequiredError',
          ),
        ),
      );
      expect(harness.sent, hasLength(1));
    });
  });

  group('create', () {
    const duplicate = {
      'code': '23505',
      'message':
          'duplicate key value violates unique constraint "vehicles_plate_key"',
    };
    const payload = {'plate': 'ABC123', 'category_id': 2};

    Matcher failsWith(String code) =>
        throwsA(isA<ValidationFailure>().having((f) => f.code, 'code', code));

    test('Success: a new plate returns the vehicle', () async {
      final harness = _harness(status: 201);

      final vehicle = await harness.remote.create(payload);

      expect(vehicle.id, 7);
      expect(harness.sent.single.method, 'POST');
      expect(jsonDecode(harness.sent.single.body), payload);
    });

    test('Failure: a plate the lot can read is a duplicate', () async {
      final harness = _scripted([
        (409, duplicate, const {}),
        (200, [_row], const {}),
      ]);

      await expectLater(
        harness.remote.create(payload),
        failsWith('DuplicatePlateError'),
      );
      expect(harness.sent.last.url.queryParameters['plate'], 'eq.ABC123');
    });

    test('Security: a plate the lot cannot read is not in this lot', () async {
      final harness = _scripted([
        (409, duplicate, const {}),
        (200, const <Object>[], const {}),
      ]);

      await expectLater(
        harness.remote.create(payload),
        failsWith(ClientFailureCodes.vehicleNotInLot),
      );
    });

    test('Failure: a failed lookup keeps the first answer', () async {
      final harness = _scripted([
        (409, duplicate, const {}),
        (400, {'code': 'P0001', 'message': 'LotRequiredError'}, const {}),
      ]);

      await expectLater(
        harness.remote.create(payload),
        failsWith('DuplicatePlateError'),
      );
    });

    test('Failure: another refusal is not looked up', () async {
      final harness = _harness(
        status: 403,
        body: {'code': '42501', 'message': 'row-level security'},
      );

      await expectLater(
        harness.remote.create(payload),
        failsWith('PermissionDeniedError'),
      );
      expect(harness.sent, hasLength(1));
    });
  });

  test('Success: update goes through the lot-scoped RPC', () async {
    final harness = _harness();
    final vehicle = await harness.remote.update(7, {
      'color': 'blue',
      'brand': 'Renault',
    }, baseVersion: 3);

    expect(vehicle.id, 7);
    expect(vehicle.color, 'blue');
    expect(vehicle.version, 4);

    final request = harness.sent.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/rest/v1/rpc/update_vehicle_details');
    expect(jsonDecode(request.body), {
      'p_id': 7,
      'p_patch': {'color': 'blue', 'brand': 'Renault'},
      'p_base_version': 3,
    });
  });

  test('Success: no base version is sent as null', () async {
    final harness = _harness();
    await harness.remote.update(7, {'color': null});
    expect(jsonDecode(harness.sent.single.body), {
      'p_id': 7,
      'p_patch': {'color': null},
      'p_base_version': null,
    });
  });

  test('Failure: a version conflict keeps its failure type', () async {
    final harness = _harness(
      status: 400,
      body: {'message': 'VersionConflictError'},
    );
    await expectLater(
      harness.remote.update(7, {'color': 'red'}, baseVersion: 2),
      throwsA(
        isA<Failure>().having(
          (failure) => failure.code,
          'code',
          'VersionConflictError',
        ),
      ),
    );
  });

  test('Security: an out-of-lot vehicle surfaces as not found', () async {
    final harness = _harness(
      status: 400,
      body: {'message': 'VehicleNotFoundError'},
    );
    await expectLater(
      harness.remote.update(7, {'color': 'red'}),
      throwsA(
        isA<Failure>().having(
          (failure) => failure.code,
          'code',
          'VehicleNotFoundError',
        ),
      ),
    );
  });
}
