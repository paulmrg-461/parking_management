import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/check_out/application/check_out_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_vehicle.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_receipt.dart';
import 'package:parking_management/features/check_out/domain/entities/open_session.dart';
import 'package:parking_management/features/check_out/domain/entities/capacity_snapshot.dart';
import 'package:parking_management/features/check_out/domain/entities/occupancy_snapshot.dart';
import 'package:parking_management/features/check_out/domain/entities/slot_board.dart';
import 'package:parking_management/features/check_out/domain/entities/today_summary.dart';
import 'package:parking_management/features/check_out/domain/entities/dashboard_trend.dart';
import 'package:parking_management/features/check_out/domain/entities/lot_setup_status.dart';
import 'package:parking_management/features/check_out/domain/entities/occupancy_forecast.dart';
import 'package:parking_management/features/check_out/domain/repositories/check_out_repository.dart';

class _FakeCheckOutRepository implements CheckOutRepository {
  List<OpenSession> sessions = [];
  int? total;
  Failure? listError;
  Failure? checkOutError;
  Failure? previewError;
  Object? unexpected;
  CheckOutReceipt? receipt;
  final List<int> offsets = [];
  String? lastPlate;
  String? checkedOutPlate;
  int checkOutCalls = 0;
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
    if (listError != null) {
      throw listError!;
    }
    return PagedResult(
      sessions.skip(offset).take(limit).toList(),
      total: total,
    );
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

  test('Security: a second check-out while one is in progress is ignored',
      () async {
    await cubit.loadOpenSessions();
    repository.checkOutGate = Completer<void>();

    final first = cubit.checkOut(1);
    await Future<void>.delayed(Duration.zero);
    await cubit.checkOut(1);
    repository.checkOutGate!.complete();
    await first;

    expect(repository.checkOutCalls, 1);
  });

  test('Success: a paid session still sends a normal method', () async {
    await cubit.loadOpenSessions();

    await cubit.checkOut(1, paymentMethod: 'cash');

    expect(repository.lastPaymentMethod, 'cash');
  });

  test(
    'Success: check-out reports the receipt and drops the closed session',
    () async {
      await cubit.loadOpenSessions();

      await cubit.checkOut(1);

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

      await cubit.checkOut(1);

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

    await cubit.checkOut(2);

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

      await cubit.checkOut(-7);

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

      await paged.checkOut(2);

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

      await cubit.checkOut(1);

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
}
