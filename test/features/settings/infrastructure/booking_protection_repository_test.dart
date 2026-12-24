import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/features/settings/domain/entities/booking_protection.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/settings/infrastructure/booking_protection_remote_data_source.dart';
import 'package:parking_management/features/settings/infrastructure/booking_protection_repository_impl.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_local_data_source.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeLocal implements ParkingSettingsLocalDataSource {
  ParkingSettings? cached = const ParkingSettings(name: 'A', version: 4);
  final upserts = <(ParkingSettings, int?)>[];

  @override
  Future<ParkingSettings?> read() async => cached;

  @override
  Future<void> upsert(ParkingSettings settings, {int? lotId}) async =>
      upserts.add((settings, lotId));

  @override
  Future<Uint8List?> readLogo(int version) async => null;

  @override
  Future<void> putLogo(int version, Uint8List bytes) async {}
}

const _base = BookingProtection(lotId: 2, captcha: false, hourlyLimit: 20);

/// PostgREST stand-in: a settings row plus the RPC that edits it.
class _Server {
  Map<String, dynamic>? row = {
    'public_booking_captcha': false,
    'public_booking_hourly_limit': 20,
    'version': 4,
  };
  String? rpcError;
  bool offline = false;
  bool readsFail = false;

  /// Answer of `public-booking` to the captcha status call.
  (int, Object) function = (200, {'captcha_configured': true});

  /// Bumps the RPC adds on top of its own (another admin's edit).
  int foreignEdits = 0;
  final sent = <http.Request>[];

  Future<http.Response> handle(http.Request request) async {
    sent.add(request);
    if (offline) {
      throw http.ClientException('offline');
    }
    if (request.url.path.contains('/functions/')) {
      return _json(function.$2, request, function.$1);
    }
    return request.url.path.contains('/rpc/') ? _rpc(request) : _read(request);
  }

  http.Response _read(http.Request request) => readsFail
      ? _json({'message': 'down'}, request, 503)
      : _json([?row], request);

  http.Response _rpc(http.Request request) {
    if (rpcError case final message?) {
      return _json({'message': message, 'code': 'P0001'}, request, 400);
    }
    final params = jsonDecode(request.body) as Map<String, dynamic>;
    final current = row!;
    row = {
      'public_booking_captcha':
          params['p_captcha'] ?? current['public_booking_captcha'],
      'public_booking_hourly_limit':
          params['p_hourly_limit'] ?? current['public_booking_hourly_limit'],
      'version': (current['version'] as int) + 1 + foreignEdits,
    };
    return _json({
      'captcha': row!['public_booking_captcha'],
      'hourly_limit': row!['public_booking_hourly_limit'],
    }, request);
  }

  http.Response _json(Object body, http.Request request, [int status = 200]) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
}

void main() {
  late _Server server;
  late _FakeLocal local;
  late LotSession lots;
  late BookingProtectionRepositoryImpl repository;

  setUp(() {
    server = _Server();
    local = _FakeLocal();
    lots = LotSession()..select(2);
    final client = SupabaseClient(
      'http://localhost:8000',
      'anon',
      headers: {'x-lot-id': '2'},
      httpClient: MockClient(server.handle),
    );
    addTearDown(client.dispose);
    repository = BookingProtectionRepositoryImpl(
      SupabaseBookingProtectionRemoteDataSource(client),
      local,
      lots,
    );
  });

  group('load', () {
    test('Success: reads the settings row of the active lot', () async {
      expect(await repository.load(), _base);

      final request = server.sent.single;
      expect(request.url.path, endsWith('/parking_settings'));
      expect(request.url.queryParameters['lot_id'], 'eq.2');
      expect(request.headers['x-lot-id'], '2');
    });

    test('Success: no row is null, not an error', () async {
      server.row = null;

      expect(await repository.load(), isNull);
    });

    test('Failure: offline is a network failure', () async {
      server.offline = true;

      await expectLater(repository.load(), throwsA(isA<NetworkFailure>()));
    });
  });

  group('captchaServer', () {
    test('Success: reports whether the server holds the secret', () async {
      expect(await repository.captchaServer(), CaptchaServer.ready);

      server.function = (200, {'captcha_configured': false});
      expect(await repository.captchaServer(), CaptchaServer.missing);
    });

    test('Security: the call carries only the action', () async {
      await repository.captchaServer();

      final request = server.sent.single;
      expect(request.url.path, endsWith('/functions/v1/public-booking'));
      expect(jsonDecode(request.body), {'action': 'captcha_status'});
    });

    for (final (name, answer) in <(String, (int, Object))>[
      ('an old server', (400, {'message': 'InvalidDataError'})),
      ('no function', (404, {'message': 'Requested function was not found'})),
      ('a server error', (503, {'message': 'down'})),
      ('a non-boolean', (200, {'captcha_configured': 'false'})),
      ('a missing field', (200, <String, Object>{})),
      ('another body', (200, <Object>[])),
    ]) {
      test('Failure: $name reads as unknown', () async {
        server.function = answer;

        expect(await repository.captchaServer(), CaptchaServer.unknown);
      });
    }

    test('Failure: offline reads as unknown, never throws', () async {
      server.offline = true;

      expect(await repository.captchaServer(), CaptchaServer.unknown);
    });
  });

  group('save', () {
    test('Success: sends only what changed (null keeps the rest)', () async {
      final saved = await repository.save(
        _base.copyWith(hourlyLimit: 50),
        base: _base,
      );

      final rpc = server.sent.first;
      expect(rpc.url.path, endsWith('/rpc/set_public_booking_protection'));
      expect(jsonDecode(rpc.body), {'p_captcha': null, 'p_hourly_limit': 50});
      expect(saved, _base.copyWith(hourlyLimit: 50));
    });

    test('Success: the cached settings follow the row version', () async {
      await repository.save(_base.copyWith(captcha: true), base: _base);

      // Otherwise the next save of the settings form is a false conflict.
      expect(local.upserts, [
        (const ParkingSettings(name: 'A', version: 5), 2),
      ]);
    });

    test('Failure: an edit by someone else stays a conflict', () async {
      server.foreignEdits = 1;

      await repository.save(_base.copyWith(captcha: true), base: _base);

      expect(local.upserts, isEmpty);
    });

    test('Failure: a broken version read does not fail the save', () async {
      server.readsFail = true;

      final saved = await repository.save(
        _base.copyWith(captcha: true),
        base: _base,
      );

      expect(saved.captcha, isTrue);
      expect(local.upserts, isEmpty);
    });

    test('Failure: offline throws and touches nothing local', () async {
      server.offline = true;

      await expectLater(
        repository.save(_base.copyWith(captcha: true), base: _base),
        throwsA(isA<NetworkFailure>()),
      );
      expect(local.upserts, isEmpty);
    });

    test('Security: a non-admin gets the typed refusal', () async {
      server.rpcError = 'AdminRequiredError';

      await expectLater(
        repository.save(_base.copyWith(captcha: true), base: _base),
        throwsA(
          isA<ValidationFailure>().having(
            (failure) => failure.code,
            'code',
            'AdminRequiredError',
          ),
        ),
      );
    });

    test('Security: the write targets the lot that was loaded', () async {
      lots.select(9);

      await repository.save(_base.copyWith(captcha: true), base: _base);

      expect(server.sent.first.headers['x-lot-id'], '2');
      expect(local.upserts, isEmpty);
    });
  });
}
