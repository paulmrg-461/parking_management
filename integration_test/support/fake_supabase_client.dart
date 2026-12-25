import 'dart:convert';

import 'package:http/http.dart' as http;

import 'fake_parking_backend.dart';

/// The only faked boundary of the workflow tests: an HTTP client that answers
/// like GoTrue + PostgREST in front of [FakeParkingBackend]. Everything above
/// it (the Supabase SDK, `ResilientHttpClient`, data sources, repositories)
/// is the production code.
class FakeSupabaseClient extends http.BaseClient {
  FakeSupabaseClient(this.backend, this.staff);

  static const url = 'http://supabase.test';
  static const pin = '123456';

  static const _writes = {
    'check_in',
    'check_out',
    'open_shift',
    'close_shift',
    'add_cash_movement',
    'register_pass_payment',
  };

  final FakeParkingBackend backend;
  final List<Staff> staff;

  /// While false every request fails like a socket without a route.
  bool reachable = true;

  /// Requests without a handler. They answer like a missing function, and the
  /// harness fails the test so a new endpoint is never silently ignored.
  final Set<String> unhandled = {};

  final Set<String> _loseNextResponseOf = {};

  /// Commits the next [rpc] but drops its response, as when the link dies
  /// between the server's commit and the client's read.
  void loseNextResponseOf(String rpc) => _loseNextResponseOf.add(rpc);

  final Set<String> _garbleNextResponseOf = {};

  /// Commits the next [rpc] but a proxy replaces the answer with its own page.
  /// Unlike a lost response, the app cannot tell it from a refusal.
  void garbleNextResponseOf(String rpc) => _garbleNextResponseOf.add(rpc);

  /// Runs on every request, so the harness knows when the app is quiet.
  void Function() onRequest = () {};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    onRequest();
    final body = utf8.decode(await request.finalize().toBytes());
    if (!reachable) {
      throw http.ClientException('Network is unreachable', request.url);
    }
    final reply = _guard(() => _route(_Call(request, body)));
    final endpoint = request.url.pathSegments.last;
    if (_loseNextResponseOf.remove(endpoint)) {
      throw http.ClientException('Connection reset by peer', request.url);
    }
    return _garbleNextResponseOf.remove(endpoint)
        ? _proxyPage(request)
        : reply.toResponse(request);
  }

  static http.StreamedResponse _proxyPage(http.BaseRequest request) =>
      http.StreamedResponse(
        Stream.value(utf8.encode('<html>Blocked by the gateway</html>')),
        403,
        request: request,
        headers: {'content-type': 'text/html'},
      );

  _Reply _guard(_Reply Function() handle) {
    try {
      return handle();
    } on RuleViolation catch (violation) {
      return _Reply({
        'code': 'P0001',
        'message': violation.code,
        'details': violation.detail,
        'hint': violation.hint,
      }, status: 400);
    }
  }

  _Reply _route(_Call call) {
    final segments = call.url.pathSegments;
    if (segments.first == 'auth') {
      return _auth(call);
    }
    final caller = _callerOf(call);
    if (caller == null) {
      return const _Reply({
        'code': 'PGRST301',
        'message': 'JWT expired',
      }, status: 401);
    }
    return segments.contains('rpc') ? _rpc(call, caller) : _table(call, caller);
  }

  // ---- GoTrue --------------------------------------------------------------

  _Reply _auth(_Call call) => switch (call.url.pathSegments.last) {
    'token' => _token(call),
    'logout' => const _Reply(null, status: 204),
    _ => _missing(call),
  };

  _Reply _token(_Call call) {
    final email = '${call.json['email']}';
    final account = _named(email.split('@').first);
    if (account == null || call.json['password'] != pin) {
      return const _Reply({
        'code': 400,
        'error_code': 'invalid_credentials',
        'msg': 'Invalid login credentials',
      }, status: 400);
    }
    return _Reply({
      'access_token': _jwtFor(account),
      'token_type': 'bearer',
      'expires_in': 3600,
      'refresh_token': 'refresh-${account.username}',
      'user': {
        'id': _authId(account),
        'aud': 'authenticated',
        'email': email,
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
      },
    });
  }

  Staff? _named(String username) =>
      staff.where((account) => account.username == username).firstOrNull;

  Staff? _callerOf(_Call call) {
    final token = (call.headers['Authorization'] ?? '').split(' ').last;
    return staff.where((account) => _jwtFor(account) == token).firstOrNull;
  }

  static String _authId(Staff account) =>
      '00000000-0000-4000-8000-${'${account.id}'.padLeft(12, '0')}';

  static String _jwtFor(Staff account) {
    String part(Object value) =>
        base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
    final claims = {'sub': _authId(account), 'exp': 4102444800};
    return '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part(claims)}.c2ln';
  }

  // ---- PostgREST functions -------------------------------------------------

  _Reply _rpc(_Call call, Staff caller) {
    final name = call.url.pathSegments.last;
    return _writes.contains(name)
        ? _Reply(backend.write(name, call.json, caller))
        : _read(call, caller);
  }

  _Reply _read(_Call call, Staff caller) =>
      switch (call.url.pathSegments.last) {
        'my_lots' => _Reply([_lotFor(caller)]),
        'current_shift' => _Reply(backend.currentShift(caller)),
        'list_shifts' => const _Reply(<Object?>[]),
        'stored_write_result' => _Reply(
          backend.storedResult('${call.json['p_key']}', caller),
        ),
        'pending_pass_payments' => _Reply(backend.pendingPassPayments(caller)),
        'pass_payment_receipt' => _Reply(
          backend.passReceipt(call.json['p_monthly_pass_id'] as int, caller),
        ),
        'check_out_preview' => _Reply(
          backend.preview(call.json['p_session_id'] as int),
        ),
        'occupancy_snapshot' => _Reply(_occupancy()),
        'dashboard_today' => _Reply(_today()),
        'search_vehicles' => _Reply(_searchVehicles(call.json)),
        'slot_board' ||
        'capacity_snapshot' => const _Reply({'car_capacity': 20}),
        'lot_setup_status' => const _Reply(_completeSetup),
        'dashboard_trend' => const _Reply({'days': <Object?>[]}),
        'occupancy_forecast' => const _Reply({'status': 'disabled'}),
        'session_access_token' => const _Reply('receipt-token'),
        // Optional modules this lot has not turned on.
        'bay_occupancy' => const _Reply({'sensors_enabled': false}),
        'fiscal_config' => const _Reply({'mode': 'off'}),
        'loyalty_plate_status' => const _Reply({'enabled': false}),
        'pricing_quote' => const _Reply({'enabled': false}),
        'pricing_session_lock' => const _Reply(null),
        'list_uninvoiced_pass_payments' ||
        'list_active_reservations' ||
        'list_active_merchants' => const _Reply(<Object?>[]),
        _ => _missing(call),
      };

  /// `search_vehicles` (0185): literal text on plate, owner name and phone.
  Map<String, dynamic> _searchVehicles(Map<String, dynamic> params) {
    final term = '${params['p_query'] ?? ''}'.trim().toUpperCase();
    final matching = [
      for (final vehicle in backend.vehicles)
        if (['plate', 'owner_name', 'owner_phone'].any(
          (field) => '${vehicle[field] ?? ''}'.toUpperCase().contains(term),
        ))
          vehicle,
    ];
    return {
      'total': matching.length,
      'items': matching
          .skip(params['p_offset'] as int)
          .take(params['p_limit'] as int)
          .toList(),
    };
  }

  Map<String, dynamic> _today() => {
    'entries': backend.sessions.length,
    'exits': backend.sessions.length - backend.openSessions.length,
    'open_now': backend.openSessions.length,
  };

  static const _completeSetup = {
    'categories': 1,
    'tariffs': 1,
    'car_capacity': 20,
    'spots': 0,
    'has_address': true,
    'has_phone': true,
  };

  Map<String, dynamic> _lotFor(Staff caller) => {
    'id': FakeParkingBackend.lotId,
    'code': 'CENTRO',
    'name': 'Parqueadero Centro',
    'timezone': 'America/Bogota',
    'role': caller.role,
    'active': true,
    'address': 'Calle 1 # 2-3',
  };

  Map<String, dynamic> _occupancy() {
    final car = backend.categories.first;
    final count = backend.openSessions.length;
    return {
      'total_open': count,
      'total_capacity': car['capacity'],
      'by_category': [
        {
          'category_id': car['id'],
          'category_name': car['name'],
          'count': count,
          'capacity': car['capacity'],
          'is_full': false,
        },
      ],
    };
  }

  // ---- PostgREST tables ----------------------------------------------------

  _Reply _table(_Call call, Staff caller) {
    final rows = switch (call.url.pathSegments.last) {
      'users' => [_profileOf(caller)],
      'categories' => backend.categories,
      'tariffs' => backend.tariffs,
      'vehicles' => backend.vehicles,
      'open_sessions_view' => backend.openSessions.toList(),
      'monthly_passes' => backend.passes,
      'notifications' => backend.notifications,
      'pass_renewal_offers' => <Map<String, dynamic>>[],
      'parking_settings' => [_settings],
      _ => null,
    };
    if (rows == null || call.method != 'GET') {
      return _missing(call);
    }
    return call.select(rows);
  }

  Map<String, dynamic> _profileOf(Staff account) => {
    'id': account.id,
    'username': account.username,
    'display_name': account.username,
    'role': account.role,
    'is_active': true,
    'is_platform_admin': false,
    'auth_user_id': _authId(account),
  };

  static const _settings = {
    'name': 'Parqueadero Centro',
    'address': 'Calle 1 # 2-3',
    'schedule': '24 horas',
    'phone': '',
    'website': '',
    'whatsapp': '',
    'version': 1,
  };

  _Reply _missing(_Call call) {
    unhandled.add('${call.method} ${call.url.path}');
    return const _Reply({
      'code': 'PGRST202',
      'message': 'Could not find the function in the schema cache',
    }, status: 404);
  }
}

class _Reply {
  const _Reply(this.body, {this.status = 200, this.headers = const {}});

  final Object? body;
  final int status;
  final Map<String, String> headers;

  http.StreamedResponse toResponse(http.BaseRequest request) =>
      http.StreamedResponse(
        Stream.value(utf8.encode(status == 204 ? '' : jsonEncode(body))),
        status,
        request: request,
        headers: {
          'content-type': 'application/json; charset=utf-8',
          ...headers,
        },
      );
}

class _Call {
  _Call(http.BaseRequest request, this._body)
    : url = request.url,
      method = request.method,
      headers = request.headers;

  final Uri url;
  final String method;
  final Map<String, String> headers;
  final String _body;

  Map<String, dynamic> get json => _body.isEmpty
      ? const {}
      : Map<String, dynamic>.from(jsonDecode(_body) as Map);

  /// Applies the `eq`/`ilike` filters and the requested page, and reports the
  /// exact total the way PostgREST does.
  _Reply select(List<Map<String, dynamic>> rows) {
    final matching = rows.where(_matches).toList();
    if ((headers['Accept'] ?? '').contains('vnd.pgrst.object')) {
      return _Reply(matching.single);
    }
    final offset = int.parse(url.queryParameters['offset'] ?? '0');
    final limit = int.parse(url.queryParameters['limit'] ?? '1000');
    final page = matching.skip(offset).take(limit).toList();
    final last = offset + page.length - 1;
    final range = page.isEmpty ? '*' : '$offset-$last';
    return _Reply(
      page,
      headers: {'content-range': '$range/${matching.length}'},
    );
  }

  bool _matches(Map<String, dynamic> row) =>
      url.queryParameters.entries.every((filter) {
        final value = '${row[filter.key]}';
        final condition = filter.value;
        if (condition.startsWith('eq.')) {
          return value == condition.substring(3);
        }
        if (condition.startsWith('ilike.')) {
          final text = condition.substring(6).replaceAll('%', '');
          return value.toUpperCase().contains(text.toUpperCase());
        }
        return true;
      });
}
