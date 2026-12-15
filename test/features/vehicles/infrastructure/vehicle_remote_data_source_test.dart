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

void main() {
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
