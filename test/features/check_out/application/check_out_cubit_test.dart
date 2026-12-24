import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/write_attempt.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/check_out/application/check_out_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_vehicle.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_receipt.dart';
import 'package:parking_management/features/check_out/domain/entities/open_session.dart';
import 'package:parking_management/features/check_out/domain/entities/submitted_charge.dart';
import 'package:parking_management/features/check_out/domain/entities/capacity_snapshot.dart';
import 'package:parking_management/features/check_out/domain/entities/occupancy_snapshot.dart';
import 'package:parking_management/features/check_out/domain/entities/slot_board.dart';
import 'package:parking_management/features/check_out/domain/entities/today_summary.dart';
import 'package:parking_management/features/check_out/domain/entities/dashboard_trend.dart';
import 'package:parking_management/features/check_out/domain/entities/lot_setup_status.dart';
import 'package:parking_management/features/check_out/domain/entities/occupancy_forecast.dart';
import 'package:parking_management/features/check_out/domain/repositories/check_out_repository.dart';

import '../../../helpers/cubit_errors.dart';

class _FakeCheckOutRepository implements CheckOutRepository {
  @override
  Future<CheckOutReceipt> storedReceipt(SubmittedCharge charge) =>
      throw UnimplementedError();

  List<OpenSession> sessions = [];
  int? total;
  Object? listError;
  Failure? checkOutError;
  Failure? previewError;
  Object? unexpected;
  CheckOutReceipt? receipt;
  final List<int> offsets = [];
  String? lastPlate;
  String? checkedOutPlate;
  int checkOutCalls = 0;

  /// Holds the list requests started while it is set; each one answers with
  /// the rows (or error) that existed when it was sent.
  Completer<void>? listGate;
  Completer<void>? checkOutGate;
  DateTime? checkedOutEntry;

  @override
  Future<TodaySummary> todaySummary() async => TodaySummary.empty;

  @override
  Future<DashboardTrend> dashboardTrend({int days = 7}) async =>
      DashboardTrend.empty;

  @override
  Future<LotSetupStatus> lotSetup() async => LotSetupStatus.unknown;

  @override
  Future<OccupancyForecast> occupancyForecast({int horizon = 12}) async =>
      OccupancyForecast.unavailable;

  @override
  Future<SlotBoard> slotBoard() async => SlotBoard.empty;

  @override
  Future<CapacitySnapshot> capacitySnapshot() async => CapacitySnapshot.empty;

  @override
  Future<OccupancySnapshot> occupancy() async =>
      const OccupancySnapshot(totalOpen: 0, totalCapacity: 0);

  @override
  Future<PagedResult<OpenSession>> listOpenSessions({
    int offset = 0,
    int limit = defaultPageSize,
    String? plate,
  }) async {
    offsets.add(offset);
    lastPlate = plate;
    final error = listError;
    final rows = sessions.skip(offset).take(limit).toList();
    final rowTotal = total;
    await listGate?.future;
    if (error != null) {
      throw error;
    }
    return PagedResult(rows, total: rowTotal);
  }

  @override
  Future<CheckOutPreview> preview(int sessionId) async {
    final error = previewError;
    if (error != null) {
      throw error;
    }
    return CheckOutPreview(sessionId: sessionId, amount: 5000);
  }

  String? lastPaymentMethod;

  @override
  Future<CheckOutReceipt> checkOut(
    int sessionId, {
    required WriteAttempt attempt,
    String paymentMethod = 'cash',
    int discountAmount = 0,
    String? discountReason,
    bool lostTicket = false,
    String? lostTicketReason,
    String? cardType,
    int? cashReceived,
    String? plate,
    DateTime? entryTime,
  }) async {
    checkOutCalls++;
    await checkOutGate?.future;
    checkedOutPlate = plate;
    checkedOutEntry = entryTime;
    lastPaymentMethod = paymentMethod;
    if (checkOutError != null) {
      throw checkOutError!;
    }
    final unexpected = this.unexpected;
    if (unexpected != null) {
      throw unexpected;
    }
    sessions = sessions.where((s) => s.id != sessionId).toList();
    return receipt!;
  }
}

const _platesByVehicle = {10: 'ABC123', 20: 'XYZ999'};

OpenSession _session(int id, int vehicleId, {String? plate}) => OpenSession(
  id: id,
  vehicleId: vehicleId,
  entryTime: DateTime.utc(2026, 1, 1, id),
  plate: plate ?? _platesByVehicle[vehicleId] ?? '',
);

final _receipt = CheckOutReceipt(
  id: 1,
  plate: 'ABC123',
  entryTime: DateTime.utc(2026),
  exitTime: DateTime.utc(2026, 1, 1, 2),
  amountCharged: 6000,
  ticketNumber: 'TCK-000001',
);

const _attempt = WriteAttempt(clientRef: 'ref-1', lotId: 1);

void main() {
  late _FakeCheckOutRepository repository;
  late CheckOutCubit cubit;

  setUp(() {
    repository = _FakeCheckOutRepository()
      ..sessions = [_session(1, 10), _session(2, 20)]
      ..receipt = _receipt;
    cubit = CheckOutCubit(
      CheckOutVehicle(repository),
      repository,
      searchDebounce: Duration.zero,
    );
  });

  tearDown(() => cubit.close());

  CheckOutLoaded loaded() => cubit.state as CheckOutLoaded;

  test(
    'Success: plates come with each session (no vehicles download)',
    () async {
      await cubit.loadOpenSessions();

      expect(loaded().plates, {10: 'ABC123', 20: 'XYZ999'});
      expect(loaded().plateOf(loaded().visible.first), 'ABC123');
      expect(loaded().visible, hasLength(2));
    },
  );

  test('Success: search filters in the cubit after the debounce', () async {
    await cubit.loadOpenSessions();

    cubit.search('xyz');
    await Future<void>.delayed(Duration.zero);

    expect(loaded().query, 'xyz');
    expect(repository.lastPlate, 'xyz');
    expect(loaded().visible.map((s) => s.id), [2]);
    expect(loaded().sessions, hasLength(2));
  });

  test(
    'Security: a second check-out while one is in progress is ignored',
    () async {
      await cubit.loadOpenSessions();
      repository.checkOutGate = Completer<void>();

      final first = cubit.checkOut(1, attempt: _attempt);
      await Future<void>.delayed(Duration.zero);
      await cubit.checkOut(1, attempt: _attempt);
      repository.checkOutGate!.complete();
      await first;

      expect(repository.checkOutCalls, 1);
    },
  );

  test('Success: a paid session still sends a normal method', () async {
    await cubit.loadOpenSessions();

    await cubit.checkOut(1, attempt: _attempt, paymentMethod: 'cash');

    expect(repository.lastPaymentMethod, 'cash');
  });

  test(
    'Success: check-out reports the receipt and drops the closed session',
    () async {
      await cubit.loadOpenSessions();

      await cubit.checkOut(1, attempt: _attempt);

      expect(
        loaded().submission,
        SubmissionSucceeded<CheckOutReceipt>(_receipt),
      );
      expect(loaded().sessions.map((s) => s.id), [2]);
    },
  );

  test(
    'Failure: a failed check-out keeps the list and reports the error',
    () async {
      await cubit.loadOpenSessions();
      repository.checkOutError = const ValidationFailure(
        'Session already closed',
      );

      await cubit.checkOut(1, attempt: _attempt);

      expect(loaded().sessions, hasLength(2));
      expect(
        loaded().submission,
        const SubmissionFailed('Session already closed'),
      );
    },
  );

  test('Failure: a failed first load is CheckOutFailure', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.loadOpenSessions();

    expect(cubit.state, const CheckOutFailure('offline'));
  });

  test(
    'Failure: a session without a plate falls back to "Vehicle #id"',
    () async {
      repository.sessions = [_session(1, 30, plate: '')];

      await cubit.loadOpenSessions();

      expect(loaded().plates, isEmpty);
      expect(loaded().plateOf(loaded().visible.first), 'Vehicle #30');
    },
  );

  test('Success: check-out hands the session plate and entry time to the repository', () async {
    await cubit.loadOpenSessions();

    await cubit.checkOut(2, attempt: _attempt);

    expect(repository.checkedOutPlate, 'XYZ999');
    expect(repository.checkedOutEntry, DateTime.utc(2026, 1, 1, 2));
  });

  test(
    'Success: loadMore appends the next page while X-Total-Count says so',
    () async {
      repository
        ..sessions = [for (var i = 1; i <= 60; i++) _session(i, 10)]
        ..total = 60;

      await cubit.loadOpenSessions();
      expect(loaded().hasMore, isTrue);

      await cubit.loadMore();

      expect(repository.offsets, [0, 50]);
      expect(loaded().sessions, hasLength(60));
      expect(loaded().hasMore, isFalse);
    },
  );

  test(
    'Security: without X-Total-Count no extra page is ever requested',
    () async {
      await cubit.loadOpenSessions();

      await cubit.loadMore();

      expect(loaded().hasMore, isFalse);
      expect(repository.offsets, [0]);
    },
  );

  test(
    'Security: a pending-sync (negative id) session is rejected, list intact',
    () async {
      await cubit.loadOpenSessions();

      await cubit.checkOut(-7, attempt: _attempt);

      expect(loaded().submission, isA<SubmissionFailed>());
      expect(loaded().sessions, hasLength(2));
    },
  );

  test(
    'Security: removing a closed row does not shift the next page offset',
    () async {
      repository
        ..sessions = [_session(1, 10), _session(2, 20), _session(3, 30)]
        ..total = 3;
      final paged = CheckOutCubit(
        CheckOutVehicle(repository),
        repository,
        searchDebounce: Duration.zero,
        pageSize: 2,
      );
      addTearDown(paged.close);
      await paged.loadOpenSessions();
      repository.listError = const NetworkFailure('offline');

      await paged.checkOut(2, attempt: _attempt);

      repository
        ..listError = null
        ..offsets.clear();
      await paged.loadMore();

      // The server still has 3 sessions; offset must stay at the 2 fetched.
      expect(repository.offsets, [2]);
    },
  );

  test(
    'Failure: an unexpected error still clears the in-progress submission',
    () async {
      await cubit.loadOpenSessions();
      repository.unexpected = StateError('hive');

      await cubit.checkOut(1, attempt: _attempt);

      final submission = loaded().submission;
      expect(submission, isA<SubmissionFailed>());
      expect(
        (submission as SubmissionFailed).failure?.code,
        ClientFailureCodes.unexpected,
      );
    },
  );

  test('Failure: a failed preview is null, not an error state', () async {
    await cubit.loadOpenSessions();
    repository.previewError = const NetworkFailure('offline');

    final preview = await cubit.preview(1);

    expect(preview, isNull);
    expect(cubit.state, isA<CheckOutLoaded>());
  });

  group('overlapping requests', () {
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    /// Leaves one list request (a search) waiting on the returned gate.
    Future<Completer<void>> searchInFlight(String query) async {
      final gate = repository.listGate = Completer<void>();
      cubit.search(query);
      await settle();
      repository.listGate = null;
      return gate;
    }

    test('Success: a search that outlives the check-out keeps its outcome '
        'and does not bring the closed session back', () async {
      await cubit.loadOpenSessions();
      final payment = repository.checkOutGate = Completer<void>();
      final closing = cubit.checkOut(1, attempt: _attempt);
      final search = await searchInFlight('');

      payment.complete();
      await closing;
      search.complete();
      await settle();

      expect(
        loaded().submission,
        SubmissionSucceeded<CheckOutReceipt>(_receipt),
      );
      expect(loaded().sessions.map((s) => s.id), [2]);
      expect(loaded().loadingMore, isFalse);
      await cubit.checkOut(2, attempt: _attempt);
      expect(repository.checkOutCalls, 2);
    });

    test('Security: a search sent before a check-out does not re-announce '
        'the previous one nor release the double-charge guard', () async {
      await cubit.loadOpenSessions();
      await cubit.checkOut(1, attempt: _attempt);
      final search = await searchInFlight('');
      final payment = repository.checkOutGate = Completer<void>();
      final closing = cubit.checkOut(2, attempt: _attempt);
      final seen = <CheckOutState>[];
      final subscription = cubit.stream.listen(seen.add);

      search.complete();
      await settle();

      expect(loaded().submission, const SubmissionInProgress());
      expect(
        seen.whereType<CheckOutLoaded>().map((s) => s.submission),
        everyElement(const SubmissionInProgress()),
      );
      await cubit.checkOut(2, attempt: _attempt);
      expect(repository.checkOutCalls, 2);
      payment.complete();
      await closing;
      await subscription.cancel();
    });

    test('Failure: a search that fails during a check-out keeps it in '
        'progress', () async {
      await cubit.loadOpenSessions();
      final payment = repository.checkOutGate = Completer<void>();
      final closing = cubit.checkOut(1, attempt: _attempt);
      repository.listError = const NetworkFailure('offline');
      final search = await searchInFlight('xyz');
      repository.listError = null;

      search.complete();
      await settle();

      expect(loaded().submission, const SubmissionInProgress());
      expect(loaded().loadingMore, isFalse);
      payment.complete();
      await closing;
    });

    test('Success: a query typed while the list refreshes after a check-out '
        'is not reverted', () async {
      await cubit.loadOpenSessions();
      final refresh = repository.listGate = Completer<void>();
      final closing = cubit.checkOut(1, attempt: _attempt);
      await settle();
      repository.listGate = null;
      cubit.search('xyz');
      await settle();

      refresh.complete();
      await closing;

      expect(loaded().query, 'xyz');
      expect(loaded().sessions.map((s) => s.id), [2]);
      expect(loaded().submission, isA<SubmissionSucceeded<CheckOutReceipt>>());
    });

    test('Failure: a page of the previous query is not appended', () async {
      repository
        ..sessions = [for (var i = 1; i <= 60; i++) _session(i, 10)]
        ..total = 60;
      await cubit.loadOpenSessions();
      final gate = repository.listGate = Completer<void>();
      final more = cubit.loadMore();
      repository
        ..listGate = null
        ..sessions = [_session(70, 20)]
        ..total = 1;
      cubit.search('xyz');
      await settle();

      gate.complete();
      await more;

      expect(loaded().sessions.map((s) => s.id), [70]);
      expect(loaded().total, 1);
      expect(loaded().loadingMore, isFalse);
    });

    test('Failure: an old page that fails does not report an error', () async {
      repository
        ..sessions = [for (var i = 1; i <= 60; i++) _session(i, 10)]
        ..total = 60;
      await cubit.loadOpenSessions();
      final gate = repository.listGate = Completer<void>();
      repository.listError = const NetworkFailure('offline');
      final more = cubit.loadMore();
      repository
        ..listGate = null
        ..listError = null;
      cubit.search('xyz');
      await settle();

      gate.complete();
      await more;

      expect(loaded().submission, const SubmissionIdle());
    });

    test('Security: a page requested before a check-out does not bring the '
        'closed session back', () async {
      repository
        ..sessions = [for (var i = 1; i <= 60; i++) _session(i, 10)]
        ..total = 60;
      await cubit.loadOpenSessions();
      final gate = repository.listGate = Completer<void>();
      final more = cubit.loadMore();
      repository.listGate = null;

      await cubit.checkOut(1, attempt: _attempt);
      gate.complete();
      await more;

      expect(loaded().sessions.map((s) => s.id), isNot(contains(1)));
      expect(loaded().loadingMore, isFalse);
      repository.offsets.clear();
      await cubit.loadMore();
      expect(repository.offsets, [50]);
    });

    test('Security: an unexpected refresh error is not reported as a failed '
        'payment', () async {
      await cubit.loadOpenSessions();
      repository.listError = StateError('malformed row');

      await cubit.checkOut(1, attempt: _attempt);

      expect(loaded().submission, isA<SubmissionSucceeded<CheckOutReceipt>>());
      expect(loaded().sessions.map((s) => s.id), [2]);
    });

    test('Success: the total follows the refreshed list', () async {
      repository.total = 2;
      await cubit.loadOpenSessions();
      final payment = repository.checkOutGate = Completer<void>();
      final closing = cubit.checkOut(1, attempt: _attempt);
      repository.total = 1;
      payment.complete();
      await closing;

      expect(loaded().total, 1);
      expect(loaded().hasMore, isFalse);
    });
  });

  group('list not loaded', () {
    Future<void> settle() => Future<void>.delayed(Duration.zero);

    /// Starts a load that waits on the returned gate.
    (Future<void>, Completer<void>) slowLoad() {
      final gate = repository.listGate = Completer<void>();
      final load = cubit.loadOpenSessions();
      repository.listGate = null;
      return (load, gate);
    }

    test('Success: a search during the first load wins', () async {
      final (load, gate) = slowLoad();
      repository.sessions = [_session(2, 20)];
      cubit.search('xyz');
      await settle();

      gate.complete();
      await load;

      expect(repository.lastPlate, 'xyz');
      expect(loaded().query, 'xyz');
      expect(loaded().visible.map((s) => s.id), [2]);
    });

    test('Failure: a search after a failed load asks again', () async {
      repository.listError = const NetworkFailure('offline');
      await cubit.loadOpenSessions();
      repository.listError = null;

      cubit.search('xyz');
      await settle();

      expect(loaded().query, 'xyz');
      expect(repository.lastPlate, 'xyz');
    });

    test('Success: a retry keeps the query on screen', () async {
      await cubit.loadOpenSessions();
      cubit.search('xyz');
      await settle();

      await cubit.loadOpenSessions();

      expect(loaded().query, 'xyz');
      expect(repository.lastPlate, 'xyz');
    });

    test('Failure: an older load does not overwrite a newer one', () async {
      final (oldLoad, gate) = slowLoad();
      repository.sessions = [_session(2, 20)];
      await cubit.loadOpenSessions();

      gate.complete();
      await oldLoad;

      expect(loaded().sessions.map((s) => s.id), [2]);
    });

    test('Failure: an older load that fails is ignored too', () async {
      repository.listError = const NetworkFailure('offline');
      final (oldLoad, gate) = slowLoad();
      repository.listError = null;
      await cubit.loadOpenSessions();

      gate.complete();
      await oldLoad;

      expect(loaded().sessions, hasLength(2));
    });

    test('Security: a reload keeps the double-charge guard', () async {
      await cubit.loadOpenSessions();
      final payment = repository.checkOutGate = Completer<void>();
      final closing = cubit.checkOut(1, attempt: _attempt);

      await cubit.loadOpenSessions();
      expect(loaded().submission, const SubmissionInProgress());
      expect(await cubit.checkOut(1, attempt: _attempt), isNull);
      expect(repository.checkOutCalls, 1);

      payment.complete();
      await closing;
      expect(loaded().submission, isA<SubmissionSucceeded<CheckOutReceipt>>());
      expect(loaded().sessions.map((s) => s.id), [2]);
    });

    test(
      'Security: a reload does not announce the last receipt again',
      () async {
        await cubit.loadOpenSessions();
        await cubit.checkOut(1, attempt: _attempt);
        final outcomes = <Submission>[];
        final subscription = cubit.stream.listen(
          (state) => outcomes.add(state.submission),
        );

        await cubit.loadOpenSessions();
        await settle();

        expect(
          outcomes,
          everyElement(SubmissionSucceeded<CheckOutReceipt>(_receipt)),
        );
        await subscription.cancel();
      },
    );

    test('Success: a session is charged while the list loads', () async {
      final (load, gate) = slowLoad();

      final outcome = await cubit.checkOut(
        1,
        attempt: _attempt,
        session: _session(1, 10),
      );

      expect(outcome, SubmissionSucceeded<CheckOutReceipt>(_receipt));
      expect(repository.checkedOutPlate, 'ABC123');
      expect(loaded().submission, outcome);
      gate.complete();
      await load;
      expect(loaded().sessions.map((s) => s.id), [2]);
    });

    test('Success: a session is charged although the list failed', () async {
      repository.listError = const NetworkFailure('offline');
      await cubit.loadOpenSessions();

      await cubit.checkOut(1, attempt: _attempt);

      expect(repository.checkOutCalls, 1);
      expect(cubit.state, isA<CheckOutFailure>());
      expect(
        cubit.state.submission,
        SubmissionSucceeded<CheckOutReceipt>(_receipt),
      );
    });

    test(
      'Failure: a charge during a load that cannot refresh offers a retry',
      () async {
        final (load, gate) = slowLoad();
        repository.listError = const NetworkFailure('offline');

        await cubit.checkOut(1, attempt: _attempt);
        gate.complete();
        await load;

        expect(cubit.state, isA<CheckOutFailure>());
        expect(
          cubit.state.submission,
          SubmissionSucceeded<CheckOutReceipt>(_receipt),
        );
      },
    );

    test(
      'Security: without a list a double submission is still ignored',
      () async {
        repository.listError = const NetworkFailure('offline');
        await cubit.loadOpenSessions();
        final payment = repository.checkOutGate = Completer<void>();

        final first = cubit.checkOut(1, attempt: _attempt);
        expect(await cubit.checkOut(1, attempt: _attempt), isNull);
        payment.complete();
        await first;

        expect(repository.checkOutCalls, 1);
      },
    );

    test('Failure: without a list a rejected charge is reported', () async {
      repository.listError = const NetworkFailure('offline');
      await cubit.loadOpenSessions();
      repository.checkOutError = const ValidationFailure('rejected');

      await cubit.checkOut(1, attempt: _attempt);

      expect(cubit.state.submission, const SubmissionFailed('rejected'));
    });
  });

  group('unexpected errors', () {
    late List<Object> errors;

    setUp(() {
      errors = recordCubitErrors();
      cubit = CheckOutCubit(CheckOutVehicle(repository), repository);
      addTearDown(cubit.close);
    });

    test('Failure: a broken charge is handed to addError', () async {
      final broken = StateError('hive');
      repository.unexpected = broken;

      await cubit.checkOut(1, attempt: _attempt);

      expect(errors, [broken]);
      expect(cubit.state.submission, isA<SubmissionFailed>());
    });

    test('Failure: a broken refresh keeps the paid receipt', () async {
      await cubit.loadOpenSessions();
      final broken = StateError('list');
      repository.listError = broken;

      await cubit.checkOut(1, attempt: _attempt);

      expect(errors, [broken]);
      expect(
        cubit.state.submission,
        SubmissionSucceeded<CheckOutReceipt>(_receipt),
      );
    });

    test('Security: expected failures are not app errors', () async {
      repository.checkOutError = const ValidationFailure('closed');
      await cubit.checkOut(1, attempt: _attempt);
      repository
        ..checkOutError = null
        ..listError = const NetworkFailure('offline');
      await cubit.checkOut(1, attempt: _attempt);

      expect(errors, isEmpty);
    });
  });
}
