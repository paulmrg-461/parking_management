import 'dart:convert';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/lot/lot_param.dart';
import 'package:parking_management/features/check_in/infrastructure/check_in_remote_data_source.dart';
import 'package:parking_management/features/check_out/infrastructure/check_out_remote_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late SupabaseClient client;
  late http.Request rpc;
  late void Function() onUpload;

  void select(int lotId) =>
      client.headers = {...client.headers, 'x-lot-id': '$lotId'};

  setUp(() {
    onUpload = () {};
    client = SupabaseClient(
      'http://localhost:8000',
      'anon',
      httpClient: MockClient((request) async {
        if (request.url.path.contains('/storage/')) {
          onUpload();
        } else {
          rpc = request;
        }
        return http.Response(
          jsonEncode({'Key': 'ok'}),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    select(1);
  });

  Map<String, dynamic> params() => jsonDecode(rpc.body) as Map<String, dynamic>;

  Future<void> checkIn({List<XFile> photos = const []}) =>
      SupabaseCheckInRemoteDataSource(client)
          .createCheckIn(plate: 'ABC123', photos: photos, lotId: 1)
          .then((_) {}, onError: (Object _) {});

  test('Success: the header is enough while the lot is active', () async {
    // The parameter would lock out a platform admin without a membership.
    await checkIn();

    expect(params(), isNot(contains('p_lot_id')));
    expect(rpc.headers['x-lot-id'], '1');
  });

  test('Security: switching lots during the upload keeps the lot', () async {
    onUpload = () => select(2);

    await checkIn(
      photos: [XFile.fromData(Uint8List(3), name: 'a.jpg', path: 'a.jpg')],
    );

    expect(rpc.headers['x-lot-id'], '2');
    expect(params()['p_lot_id'], 1);
  });

  test('Security: a check-out of another lot names it', () async {
    select(2);

    await SupabaseCheckOutRemoteDataSource(client)
        .checkOut(7, lotId: 1)
        .then((_) {}, onError: (Object _) {});

    expect(params()['p_lot_id'], 1);
  });

  test('Failure: without a lot nothing is invented', () {
    expect(lotParamFor(client, null), isNull);
  });
}
