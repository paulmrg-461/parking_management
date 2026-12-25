import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/features/categories/infrastructure/category_remote_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late LotSession lots;
  late SupabaseClient client;
  late List<String?> askedLots;
  late http.Response Function(http.Request request) answer;

  http.Response json(http.Request request, Object body, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
        request: request,
      );

  /// The server answers with the categories of the lot in the header.
  http.Response ofLot(http.Request request) {
    final lot = int.parse(request.headers['x-lot-id']!);
    return json(request, [
      {'id': lot * 10, 'name': 'Car $lot', 'capacity': 0, 'version': 1},
    ]);
  }

  setUp(() {
    askedLots = [];
    answer = ofLot;
    client = SupabaseClient(
      'http://localhost:8000',
      'anon',
      httpClient: MockClient((request) async {
        askedLots.add(request.headers['x-lot-id']);
        return answer(request);
      }),
    );
    addTearDown(client.dispose);
    lots = LotSession()
      ..onChanged = (id) {
        client.headers = {...client.headers, 'x-lot-id': '$id'};
      }
      ..select(1);
  });

  Future<List<int?>> listedIds() async => [
    for (final category in await SupabaseCategoryRemoteDataSource(
      client,
      lots,
    ).list())
      category.id,
  ];

  test('Success: lists the categories of the active lot', () async {
    expect(await listedIds(), [10]);
    expect(askedLots, ['1']);
  });

  test('Failure: a server error keeps its type', () async {
    answer = (request) => json(request, {'message': 'boom'}, 500);

    await expectLater(listedIds(), throwsA(isA<ServerFailure>()));
  });

  test('Security: an answer for the lot left behind is dropped', () async {
    answer = (request) {
      lots.select(2);
      return ofLot(request);
    };

    expect(await listedIds(), [20]);
    expect(askedLots, ['1', '2']);
  });
}
