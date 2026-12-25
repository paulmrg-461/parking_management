import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/network/resilient_http_client.dart';
import 'package:parking_management/core/network/supabase_error_mapper.dart';
import 'package:supabase/supabase.dart';

String _jwt(DateTime expiry, String id) {
  String part(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final exp = expiry.millisecondsSinceEpoch ~/ 1000;
  return '${part({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${part({'sub': 'u1', 'exp': exp, 'jti': id})}.sig';
}

Map<String, Object?> _session(String token) => {
  'access_token': token,
  'refresh_token': 'refresh-1',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': {
    'id': 'u1',
    'aud': 'authenticated',
    'created_at': '2026-01-01T00:00:00Z',
    'app_metadata': <String, Object?>{},
    'user_metadata': <String, Object?>{},
  },
};

http.Response _expired(http.Request request) => http.Response(
  '{"code":"PGRST303","message":"JWT expired","details":null,"hint":null}',
  401,
  headers: {'content-type': 'application/json'},
  request: request,
);

void main() {
  Future<SupabaseClient> client(
    ResilientHttpClient transport,
    String token,
  ) async {
    final client = SupabaseClient(
      'http://api.test',
      'anon',
      httpClient: transport,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    client.auth.onAuthStateChange.listen((_) {}, onError: (_) {});
    await client.auth.setInitialSession(jsonEncode(_session(token)));
    return client;
  }

  Future<Object> failureOf(Future<Object?> call) async {
    try {
      await call;
    } on Object catch (error) {
      return mapSupabaseError(error);
    }
    fail('the call should have failed');
  }

  test(
    'Failure: no network with an expired token is a network failure',
    () async {
      final token = _jwt(
        DateTime.now().subtract(const Duration(hours: 1)),
        'a',
      );
      final supabase = await client(
        ResilientHttpClient(
          MockClient((_) => throw http.ClientException('no route to host')),
        ),
        token,
      );

      // A network failure is what queues the charge; an authentication failure
      // is shown to the operator and nothing is stored.
      expect(
        await failureOf(supabase.rpc<Object?>('check_out')),
        isA<NetworkFailure>(),
      );
    },
  );

  group('a token the server says is expired and the device does not', () {
    final late1 = _jwt(DateTime.now().add(const Duration(hours: 1)), 'late');
    final fresh = _jwt(DateTime.now().add(const Duration(hours: 3)), 'fresh');

    test('Success: it is renewed once and the calls are repeated', () async {
      var renewals = 0;
      final bodies = <String>[];
      late final SupabaseClient supabase;
      final transport = ResilientHttpClient(
        MockClient((request) async {
          if (request.url.path.contains('/auth/v1/token')) {
            renewals++;
            return http.Response(
              jsonEncode(_session(fresh)),
              200,
              request: request,
            );
          }
          if (request.headers['Authorization'] != 'Bearer $fresh') {
            return _expired(request);
          }
          bodies.add(request.body);
          return http.Response('{"ok":true}', 200, request: request);
        }),
      );
      supabase = await client(transport, late1);
      transport.renewToken = () async =>
          (await supabase.auth.refreshSession()).session?.accessToken;

      await Future.wait([
        supabase.rpc<Object?>('check_out', params: {'p': 1}),
        supabase.rpc<Object?>('check_in', params: {'p': 2}),
      ]);

      expect(renewals, 1);
      expect(bodies, unorderedEquals(['{"p":1}', '{"p":2}']));
    });

    test(
      'Security: a token that stays rejected is not renewed in a loop',
      () async {
        var renewals = 0;
        final transport =
            ResilientHttpClient(
                MockClient((request) async => _expired(request)),
              )
              ..renewToken = () async {
                renewals++;
                return fresh;
              };
        final supabase = await client(transport, late1);

        for (var i = 0; i < 3; i++) {
          expect(
            await failureOf(supabase.rpc<Object?>('check_out')),
            isA<AuthenticationFailure>(),
          );
        }

        expect(renewals, 1);
      },
    );

    test('Failure: a renewal that fails leaves the first answer', () async {
      final transport = ResilientHttpClient(
        MockClient((request) async => _expired(request)),
      )..renewToken = () => throw http.ClientException('offline');
      final supabase = await client(transport, late1);

      expect(
        await failureOf(supabase.rpc<Object?>('check_out')),
        isA<AuthenticationFailure>(),
      );
    });
  });
}
