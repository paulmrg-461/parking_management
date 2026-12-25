import 'dart:convert';

/// A domain error the SQL RPCs raise (`raise exception 'NoOpenShiftError'`).
class RuleViolation implements Exception {
  const RuleViolation(this.code, {this.hint, this.detail});

  final String code;

  /// The exact rule, when [code] is a message older apps already know.
  final String? hint;
  final String? detail;
}

/// A seeded account of the fake lot.
class Staff {
  const Staff.operator(this.id, this.username) : role = 'operator';
  const Staff.admin(this.id, this.username) : role = 'admin';

  final int id;
  final String username;
  final String role;

  bool get isAdmin => role == 'admin';
}

/// A write that reached the server and changed (or replayed) something.
typedef CommittedWrite = ({String rpc, Map<String, dynamic> params});

typedef _StoredResponse = ({int userId, String rpc, String hash, Object? body});

/// In-memory stand-in for the parking schema: the subset of rules in
/// `supabase/` that the operator flows depend on. It refuses what the SQL
/// refuses instead of accepting everything, so a client that breaks a rule
/// fails here too.
class FakeParkingBackend {
  FakeParkingBackend({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const lotId = 1;
  static const hourlyRate = 3000;
  static const carCategoryId = 1;

  /// Parameters the SQL leaves out of the idempotency payload hash.
  static const _unhashed = {
    'p_idempotency_key',
    'p_lot_id',
    'p_photos',
    'p_videos',
    'p_category_id',
    'p_client_entry_time',
    'p_client_exit_time',
  };

  final DateTime Function() _clock;
  final Map<String, _StoredResponse> _idempotency = {};
  final List<CommittedWrite> committed = [];
  final List<CommittedWrite> replayed = [];

  final List<Map<String, dynamic>> categories = [
    {'id': carCategoryId, 'name': 'Carro', 'capacity': 20, 'version': 1},
  ];
  final List<Map<String, dynamic>> tariffs = [
    {
      'id': 1,
      'category_id': carCategoryId,
      'type': 'hourly',
      'amount': hourlyRate,
      'active': true,
      'version': 1,
    },
  ];
  final List<Map<String, dynamic>> vehicles = [];
  final List<Map<String, dynamic>> sessions = [];
  final List<Map<String, dynamic>> shifts = [];
  final List<Map<String, dynamic>> passes = [];
  final List<Map<String, dynamic>> passPayments = [];
  final List<Map<String, dynamic>> notifications = [];

  DateTime get _now => _clock().toUtc();

  Iterable<Map<String, dynamic>> get openSessions =>
      sessions.where((session) => session['status'] == 'open');

  /// Makes the open sessions older, so a fare never depends on wall-clock
  /// waits in the test.
  void letTimePass(Duration elapsed) {
    for (final session in openSessions) {
      final entry = DateTime.parse(session['entry_time'] as String);
      session['entry_time'] = _iso(entry.subtract(elapsed));
    }
  }

  /// A car that entered [ago] through the normal check-in rules.
  int seedCarInside(String plate, {required Duration ago}) {
    final session = _checkIn({
      'p_plate': plate,
      'p_category_id': carCategoryId,
      'p_client_entry_time': _iso(_now.subtract(ago)),
    });
    return session['id'] as int;
  }

  /// A grouped notice, the longest kind there is.
  void seedNotice() => notifications.add({
    'id': notifications.length + 1,
    'type': 'exit_free_validation',
    'title': 'Salidas sin cobro por validación',
    'body':
        'ana registró 2 salidas sin cobro con validaciones que aplicó: '
        r'ABC123 (Restaurante La Esquina, $12.000), XYZ789 (Café, $6.000).',
    'data': {'plate': 'ABC123'},
    'created_at': _iso(_now),
    'read_at': null,
  });

  /// A monthly pass whose current period still has to be paid.
  void seedUnpaidPass(String plate, {required int amount}) {
    final vehicle = _createVehicle(plate, carCategoryId);
    final start = _now.subtract(const Duration(days: 1));
    final period = {
      'start_date': _date(start),
      'end_date': _date(start.add(const Duration(days: 29))),
      'amount': amount,
    };
    final passId = passes.length + 1;
    passes.add({'id': passId, 'vehicle_id': vehicle['id'], ...period});
    passPayments.add({
      'id': passPayments.length + 1,
      'monthly_pass_id': passId,
      'vehicle_id': vehicle['id'],
      'plate': plate,
      ...period,
      'payment_method': 'cash',
      'status': 'pending',
      'due_date': period['start_date'],
    });
  }

  /// Runs the write [rpc] once per idempotency key.
  Object? write(String rpc, Map<String, dynamic> params, Staff caller) {
    final key = params['p_idempotency_key'] as String?;
    final stored = _idempotency[key];
    if (stored != null) {
      replayed.add((rpc: rpc, params: params));
      return _replay(stored, (userId: caller.id, rpc: rpc, params: params));
    }
    final body = _perform(rpc, params, caller);
    committed.add((rpc: rpc, params: params));
    if (key != null) {
      _idempotency[key] = (
        userId: caller.id,
        rpc: rpc,
        hash: _hash(params),
        body: jsonDecode(jsonEncode(body)),
      );
    }
    return body;
  }

  /// `stored_write_result` (0194): what [caller]'s own key stored, while it is
  /// still an open stay or a paid charge.
  Object? storedResult(String key, Staff caller) {
    final stored = _idempotency[key];
    if (stored == null || stored.userId != caller.id) {
      return null;
    }
    final body = stored.body! as Map<String, dynamic>;
    final current = switch (stored.rpc) {
      'check_in' => openSessions.any((row) => row['id'] == body['id']),
      'register_pass_payment' => caller.isAdmin,
      _ => false,
    };
    return current ? body : null;
  }

  Object? _replay(
    _StoredResponse stored,
    ({int userId, String rpc, Map<String, dynamic> params}) request,
  ) {
    if (stored.userId != request.userId || stored.rpc != request.rpc) {
      throw const RuleViolation('IdempotencyKeyInUseError');
    }
    if (stored.hash != _hash(request.params)) {
      throw const RuleViolation('IdempotencyKeyReusedError');
    }
    return stored.body;
  }

  static String _hash(Map<String, dynamic> params) {
    final keys = params.keys.where((key) => !_unhashed.contains(key)).toList()
      ..sort();
    return jsonEncode([
      for (final key in keys) [key, params[key]],
    ]);
  }

  Object? _perform(String rpc, Map<String, dynamic> params, Staff caller) =>
      switch (rpc) {
        'check_in' => _checkIn(params),
        'check_out' => _checkOut(params, caller),
        'open_shift' => _openShift(params, caller),
        'close_shift' => _closeShift(params, caller),
        'add_cash_movement' => _moveCash(params, caller),
        'register_pass_payment' => _payPass(params, caller),
        _ => throw StateError('$rpc is not a write of the fake backend'),
      };

  // ---- Entries -------------------------------------------------------------

  Map<String, dynamic> _checkIn(Map<String, dynamic> params) {
    final plate = (params['p_plate'] as String).trim().toUpperCase();
    final entry = _parse(params['p_client_entry_time']) ?? _now;
    if (entry.isAfter(_now.add(const Duration(minutes: 5)))) {
      throw const RuleViolation('InvalidEntryTimeError');
    }
    final vehicle =
        _vehicleOf(plate) ??
        _registerVehicle(plate, params['p_category_id'] as int?);
    if (openSessions.any((session) => session['plate'] == plate)) {
      throw const RuleViolation('DuplicateOpenSessionError');
    }
    final session = _newSession(vehicle, entry, params);
    sessions.add(session);
    return session;
  }

  Map<String, dynamic>? _vehicleOf(String plate) =>
      vehicles.where((vehicle) => vehicle['plate'] == plate).firstOrNull;

  Map<String, dynamic> _registerVehicle(String plate, int? categoryId) {
    if (categoryId == null) {
      throw const RuleViolation('VehicleNotRegisteredError');
    }
    if (!categories.any((category) => category['id'] == categoryId)) {
      throw const RuleViolation('CategoryNotFoundError');
    }
    return _createVehicle(plate, categoryId);
  }

  Map<String, dynamic> _createVehicle(String plate, int categoryId) {
    final vehicle = <String, dynamic>{
      'id': vehicles.length + 1,
      'plate': plate,
      'category_id': categoryId,
      'version': 1,
    };
    vehicles.add(vehicle);
    return vehicle;
  }

  Map<String, dynamic> _newSession(
    Map<String, dynamic> vehicle,
    DateTime entry,
    Map<String, dynamic> params,
  ) => {
    'id': sessions.length + 1,
    'vehicle_id': vehicle['id'],
    'plate': vehicle['plate'],
    'status': 'open',
    'entry_time': _iso(entry),
    'lot_id': params['p_lot_id'] ?? lotId,
    'left_keys': params['p_left_keys'] ?? false,
    'photo_count': (params['p_photos'] as List?)?.length ?? 0,
    'video_count': (params['p_videos'] as List?)?.length ?? 0,
    'has_pass': false,
    'online_paid_amount': 0,
  };

  // ---- Exits ---------------------------------------------------------------

  Map<String, dynamic> preview(int sessionId) {
    final session = _openSession(sessionId);
    final fare = _fareAt(session, _now);
    return {
      'session_id': sessionId,
      'amount': fare,
      'amount_due': fare,
      'has_pass': false,
      'elapsed_seconds': _now
          .difference(DateTime.parse(session['entry_time'] as String))
          .inSeconds,
      'day_hours': fare ~/ hourlyRate,
      'hourly_rate': hourlyRate,
      'lost_ticket_amount': 0,
      'online_paid_amount': 0,
    };
  }

  Map<String, dynamic> _openSession(int id) {
    final session = sessions.where((row) => row['id'] == id).firstOrNull;
    if (session == null) {
      throw const RuleViolation('SessionNotFoundError');
    }
    if (session['status'] != 'open') {
      throw const RuleViolation('SessionAlreadyClosedError');
    }
    return session;
  }

  /// Every started hour is charged.
  int _fareAt(Map<String, dynamic> session, DateTime exit) {
    final entry = DateTime.parse(session['entry_time'] as String);
    final minutes = exit.difference(entry).inMinutes;
    return (minutes ~/ 60 + 1) * hourlyRate;
  }

  Map<String, dynamic> _checkOut(Map<String, dynamic> params, Staff caller) {
    final session = _openSession(params['p_session_id'] as int);
    final exit = _parse(params['p_client_exit_time']) ?? _now;
    _requireValidExit(session, exit);
    if ((params['p_discount_amount'] as int? ?? 0) > 0 && !caller.isAdmin) {
      throw const RuleViolation('AdminRequiredError');
    }
    final fare = _fareAt(session, exit);
    final cash = params['p_cash_received'] as int?;
    if (cash != null && cash < fare) {
      throw const RuleViolation('InvalidCashReceivedError');
    }
    final method = params['p_payment_method'] as String? ?? 'cash';
    // No car of this lot has a valid pass, so both need an admin (0192).
    if (const {'exempt', 'monthly_pass'}.contains(method) && !caller.isAdmin) {
      throw const RuleViolation(
        'AdminRequiredError',
        hint: 'ExitMethodAdminError',
      );
    }
    session.addAll({
      'status': 'closed',
      'exit_time': _iso(exit),
      'amount_charged': fare,
      'payment_method': method,
    });
    _shiftOf(caller)?.update(
      '${method}_sales',
      (sum) => (sum as int) + fare,
      ifAbsent: () => fare,
    );
    _shiftOf(caller)?.update('session_count', (count) => (count as int) + 1);
    return _receipt(session, cash);
  }

  void _requireValidExit(Map<String, dynamic> session, DateTime exit) {
    final entry = DateTime.parse(session['entry_time'] as String);
    if (exit.isBefore(_now.subtract(const Duration(hours: 12)))) {
      throw const RuleViolation('StaleExitTimeError');
    }
    if (!exit.isAfter(entry) ||
        exit.isAfter(_now.add(const Duration(minutes: 5)))) {
      throw const RuleViolation('InvalidExitTimeError');
    }
  }

  Map<String, dynamic> _receipt(Map<String, dynamic> session, int? cash) {
    final fare = session['amount_charged'] as int;
    return {
      ...session,
      'gross_amount': fare,
      'fare_adjustments': <Object?>[],
      'ticket_number': 'TCK-CENTRO-${'${session['id']}'.padLeft(6, '0')}',
      'cash_received': cash,
      'cash_change': cash == null ? null : cash - fare,
      'discount_amount': 0,
      'lost_ticket': false,
    };
  }

  // ---- Shifts --------------------------------------------------------------

  Map<String, dynamic>? _shiftOf(Staff operator) => shifts
      .where(
        (shift) =>
            shift['operator_id'] == operator.id && shift['closed_at'] == null,
      )
      .firstOrNull;

  Map<String, dynamic>? currentShift(Staff caller) {
    final shift = _shiftOf(caller);
    return shift == null ? null : _withTotals(shift);
  }

  Map<String, dynamic> _openShift(Map<String, dynamic> params, Staff caller) {
    if (_shiftOf(caller) != null) {
      throw const RuleViolation('ShiftAlreadyOpenError');
    }
    final shift = <String, dynamic>{
      'id': shifts.length + 1,
      'operator_id': caller.id,
      'opened_at': _iso(_now),
      'closed_at': null,
      'opening_float': params['p_opening_float'],
      'session_count': 0,
      for (final method in const ['cash', 'card', 'transfer'])
        '${method}_sales': 0,
      'pass_cash_sales': 0,
      'pass_payments': 0,
      'withdrawals': 0,
      'deposits': 0,
    };
    shifts.add(shift);
    return _withTotals(shift);
  }

  Map<String, dynamic> _closeShift(Map<String, dynamic> params, Staff caller) {
    final shift = _shiftOf(caller);
    if (shift == null) {
      throw const RuleViolation('NoOpenShiftError');
    }
    final counted = params['p_counted_cash'] as int;
    shift.addAll({
      'closed_at': _iso(_now),
      'counted_cash': counted,
      'notes': params['p_notes'],
    });
    return _withTotals(shift);
  }

  /// A withdrawal cannot exceed the expected cash (0191).
  Map<String, dynamic> _moveCash(Map<String, dynamic> params, Staff caller) {
    final shift = _shiftOf(caller);
    if (shift == null) {
      throw const RuleViolation('NoOpenShiftError');
    }
    final amount = params['p_amount'] as int;
    final withdrawal = params['p_type'] == 'withdrawal';
    final available = _withTotals(shift)['expected_cash'] as int;
    if (withdrawal && amount > available) {
      throw RuleViolation(
        'InvalidCashMovementAmount',
        hint: 'WithdrawalExceedsCashError',
        detail: '$available',
      );
    }
    shift.update(
      withdrawal ? 'withdrawals' : 'deposits',
      (sum) => (sum as int) + amount,
    );
    return _withTotals(shift);
  }

  Map<String, dynamic> _withTotals(Map<String, dynamic> shift) {
    final passCash = shift['pass_cash_sales'] as int;
    final expected =
        (shift['opening_float'] as int) +
        (shift['cash_sales'] as int) +
        passCash +
        (shift['deposits'] as int) -
        (shift['withdrawals'] as int);
    final counted = shift['counted_cash'] as int?;
    return {
      ...shift,
      'expected_cash': expected,
      'difference': counted == null ? null : counted - expected,
      'revenue': (shift['cash_sales'] as int) + (shift['card_sales'] as int),
      'pass_sales': passCash,
      'exempt_sales': shift['exempt_sales'] ?? 0,
      'online_sales': 0,
      'discounts': 0,
    };
  }

  // ---- Monthly passes ------------------------------------------------------

  List<Map<String, dynamic>> pendingPassPayments(Staff caller) {
    _requireAdmin(caller);
    return [
      for (final payment in passPayments)
        if (payment['status'] == 'pending') payment,
    ];
  }

  Map<String, dynamic> _payPass(Map<String, dynamic> params, Staff caller) {
    _requireAdmin(caller);
    final payment = passPayments
        .where((row) => row['id'] == params['p_payment_id'])
        .firstOrNull;
    if (payment == null) {
      throw const RuleViolation('PaymentNotFoundError');
    }
    if (payment['status'] != 'pending') {
      throw const RuleViolation('PaymentAlreadyProcessedError');
    }
    final method = params['p_payment_method'] as String;
    if (method == 'cash') {
      _addPassCash(payment['amount'] as int, caller);
    }
    payment.addAll({
      'status': 'paid',
      'payment_method': method,
      'paid_at': _iso(_now),
      'paid_by': caller.username,
    });
    return {...payment};
  }

  /// `pass_payment_receipt` (0200), in the zone of the lot (Bogota, UTC-5).
  Map<String, dynamic>? passReceipt(int passId, Staff caller) {
    _requireAdmin(caller);
    final payment = passPayments
        .where((row) => row['monthly_pass_id'] == passId)
        .firstOrNull;
    if (payment == null) {
      throw const RuleViolation('PaymentNotFoundError');
    }
    if (payment['status'] != 'paid') {
      return null;
    }
    final paidAt = _parse(payment['paid_at'])!;
    return {
      'payment_id': payment['id'],
      'plate': payment['plate'],
      'amount': payment['amount'],
      'payment_method': payment['payment_method'],
      'paid_at_local': _iso(
        paidAt.subtract(const Duration(hours: 5)),
      ).substring(0, 19),
      'due_date': payment['due_date'],
      'period_start': payment['start_date'],
      'period_end': payment['end_date'],
      'registered_by': payment['paid_by'],
      'voided': false,
    };
  }

  void _addPassCash(int amount, Staff caller) {
    final shift = _shiftOf(caller);
    if (shift == null) {
      throw const RuleViolation('NoOpenShiftError');
    }
    shift
      ..update('pass_cash_sales', (sum) => (sum as int) + amount)
      ..update('pass_payments', (count) => (count as int) + 1);
  }

  void _requireAdmin(Staff caller) {
    if (!caller.isAdmin) {
      throw const RuleViolation('AdminRequiredError');
    }
  }

  static DateTime? _parse(Object? value) =>
      value == null ? null : DateTime.parse(value as String).toUtc();

  static String _iso(DateTime value) => value.toUtc().toIso8601String();

  static String _date(DateTime value) => _iso(value).substring(0, 10);
}
