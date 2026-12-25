import 'dart:async';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/write_attempt.dart';
import 'package:parking_management/app/di/injection.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/widgets/app_icon_button.dart';
import 'package:parking_management/core/network/connectivity_cubit.dart';
import 'package:parking_management/core/network/connectivity_service.dart';
import 'package:parking_management/core/widgets/filter_bar.dart';
import 'package:parking_management/core/widgets/qr_code.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/core/storage/key_value_store.dart';
import 'package:parking_management/features/check_out/application/check_out_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_flow_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_follow_up.dart';
import 'package:parking_management/features/check_out/application/check_out_preferences.dart';
import 'package:parking_management/features/check_out/application/desk_options_service.dart';
import 'package:parking_management/features/notifications/application/notifications_cubit.dart';
import 'package:parking_management/features/notifications/domain/entities/app_notification.dart';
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
import 'package:parking_management/features/check_out/presentation/check_out_page.dart';
import 'package:parking_management/features/evidence/domain/repositories/session_evidence_repository.dart';
import 'package:parking_management/features/damage_comparison/application/attach_exit_evidence.dart';
import 'package:parking_management/features/damage_comparison/domain/repositories/exit_evidence_repository.dart';
import 'package:parking_management/features/evidence/application/session_evidence_loader.dart';
import 'package:parking_management/features/evidence/presentation/session_evidence_sheet.dart';
import 'package:parking_management/features/receipt_printing/domain/ports/receipt_printer.dart';
import 'package:parking_management/features/receipt_printing/domain/entities/bluetooth_printer.dart';
import 'package:parking_management/features/receipt_printing/application/receipt_printing.dart';
import 'package:parking_management/core/receipt/receipt_labels.dart';
import 'package:parking_management/core/receipt/receipt_data.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/invoicing/application/fiscal_config_loader.dart';
import 'package:parking_management/features/invoicing/domain/repositories/invoicing_repository.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/home/application/dashboard_cubit.dart';
import 'package:parking_management/features/plate_scanning/domain/ports/plate_image_capture.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_check_out_repository.dart';
import '../../../helpers/fake_key_value_store.dart';
import '../../../helpers/fake_notification_repository.dart';
import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_session_evidence_repository.dart';
import '../../../helpers/test_app.dart';
import '../../../helpers/test_png.dart';

import 'package:parking_management/features/lots/application/effective_role_cubit.dart';

import '../../../helpers/effective_role_harness.dart';

final _confirm = find.byKey(const Key('checkout_confirm'));

class _OfflineConnectivity implements ConnectivityService {
  @override
  Future<bool> isOnline() async => false;

  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();
}

class _FakeCapture implements PlateImageCapture {
  Uint8List bytes = testPng;
  Object? error;

  @override
  Future<XFile?> capture() async {
    if (error case final error?) throw error;
    return XFile.fromData(bytes, name: 'exit.png');
  }
}

class _FakeExitEvidence implements ExitEvidenceRepository {
  final List<({int sessionId, String clientRef})> uploads = [];
  Object? error;

  @override
  Future<int> attach({
    required int sessionId,
    required List<XFile> photos,
    required String clientRef,
  }) async {
    uploads.add((sessionId: sessionId, clientRef: clientRef));
    final failure = error;
    if (failure != null) throw failure;
    return photos.length;
  }
}

class _FakeCheckOutRepository implements CheckOutRepository {
  @override
  Future<CheckOutReceipt> storedReceipt(SubmittedCharge charge) =>
      throw UnimplementedError();

  bool receiptPending = false;

  /// Holds the preview open so the page stays in its busy state.
  Completer<void>? previewGate;
  int previewCalls = 0;

  Failure? checkOutError;
  Failure? previewError;
  int listCalls = 0;
  bool hasPass = false;
  bool empty = false;

  /// The list cannot be read, but a single plate still resolves.
  bool listDown = false;
  CheckOutPreview? previewToReturn;
  bool? lastLostTicket;
  String? lastLostTicketReason;
  String? lastCardType;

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

  bool firstHasPass = false;
  int firstOnlinePaid = 0;

  static const _plates = {1: 'ABC123', 2: 'XYZ999'};

  @override
  Future<PagedResult<OpenSession>> listOpenSessions({
    int offset = 0,
    int limit = defaultPageSize,
    String? plate,
  }) async {
    listCalls++;
    if (listDown && limit > 2) {
      throw const ServerFailure('list');
    }
    if (empty) {
      return const PagedResult([], total: 0);
    }
    final all = [
      OpenSession(
        id: 1,
        vehicleId: 1,
        entryTime: DateTime(2026, 1, 1),
        plate: 'ABC123',
        hasPass: firstHasPass,
        photoCount: 2,
        leftKeys: true,
        onlinePaidAmount: firstOnlinePaid,
      ),
      OpenSession(
        id: 2,
        vehicleId: 2,
        entryTime: DateTime(2026, 1, 1),
        plate: 'XYZ999',
      ),
    ];
    final query = plate?.trim().toUpperCase() ?? '';
    final items = query.isEmpty
        ? all
        : [
            for (final session in all)
              if (_plates[session.vehicleId]!.contains(query)) session,
          ];
    return PagedResult(items, total: items.length);
  }

  @override
  Future<CheckOutPreview> preview(int sessionId) async {
    previewCalls++;
    await previewGate?.future;
    final error = previewError;
    if (error != null) {
      throw error;
    }
    return previewToReturn ??
        CheckOutPreview(
          sessionId: sessionId,
          amount: hasPass ? 0 : 5000,
          hasPass: hasPass,
        );
  }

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
    final error = checkOutError;
    if (error != null) throw error;
    lastLostTicket = lostTicket;
    lastLostTicketReason = lostTicketReason;
    lastCardType = cardType;
    return CheckOutReceipt(
      id: sessionId,
      plate: sessionId == 1 ? 'ABC123' : 'XYZ999',
      entryTime: DateTime(2026, 1, 1, 8),
      exitTime: DateTime(2026, 1, 1, 10),
      amountCharged: 5000,
      ticketNumber: 'TCK-000001',
      pendingSync: receiptPending,
    );
  }
}

class _FakePrinter implements ReceiptPrinter {
  final printed = <ReceiptData>[];

  @override
  Future<void> printPdf(ReceiptData data, ReceiptLabels labels) async =>
      printed.add(data);
}

class _NoBluetooth extends Fake implements BluetoothPrinterScanner {
  @override
  Stream<List<BluetoothPrinter>> get results => const Stream.empty();

  @override
  Stream<bool> get isScanning => const Stream.empty();

  @override
  Future<void> startScan() async {}

  @override
  Future<void> stopScan() async {}
}

T? _registered<T extends Object>() =>
    serviceLocator.isRegistered<T>() ? serviceLocator<T>() : null;

CheckOutFlowCubit _flowFor(
  CheckOutCubit sessions, {
  required bool Function() isOnline,
  required bool Function() isLotAdmin,
}) {
  final store = _registered<KeyValueStore>();
  final invoicing = _registered<InvoicingRepository>();
  final desk = DeskOptionsService();
  return CheckOutFlowCubit(
    sessions: sessions,
    desk: desk,
    activeLot: () => 1,
    followUp: CheckOutFollowUp(
      desk: desk,
      attachEvidence: _registered<AttachExitEvidence>(),
      issueFiscal: _registered<IssueFiscalDocument>(),
      isOnline: isOnline,
    ),
    fiscalConfig: invoicing == null ? null : FiscalConfigLoader(invoicing),
    preferences: store == null ? null : CheckOutPreferences(store),
    isOnline: isOnline,
    isLotAdmin: isLotAdmin,
  );
}

void main() {
  late _FakeCheckOutRepository repository;
  late FakeCheckOutRepository occupancy;
  late FakeNotificationRepository notifications;
  late NotificationsCubit notificationsCubit;

  Future<void> pumpPage(
    WidgetTester tester, {
    String? initialQuery,
    String? initialScan,
    bool firstHasPass = false,
    int firstOnlinePaid = 0,
    Future<String?> Function(BuildContext context)? scanQr,
    UserRole? role,
    String? lotRole,
    bool empty = false,
    bool listDown = false,
    SessionEvidenceRepository? evidence,
    bool offline = false,
    bool receiptPending = false,
    PlateImageCapture? capture,
    ReceiptPrinting? printing,
  }) async {
    repository = _FakeCheckOutRepository()
      ..receiptPending = receiptPending
      ..firstHasPass = firstHasPass
      ..firstOnlinePaid = firstOnlinePaid
      ..empty = empty
      ..listDown = listDown;
    occupancy = FakeCheckOutRepository();
    notifications = FakeNotificationRepository();
    notificationsCubit = NotificationsCubit(notifications);
    addTearDown(notificationsCubit.close);
    final auth = AuthCubit(
      FakeAuthRepository(
        sessionToRestore: role == null ? null : sessionFor(role),
      ),
    );
    if (role != null) {
      await auth.restore();
    }
    addTearDown(auth.close);
    final roles = await effectiveRolesFor(auth, lotRole: lotRole);
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            if (role != null) BlocProvider<AuthCubit>.value(value: auth),
            if (role != null)
              BlocProvider<EffectiveRoleCubit>.value(value: roles),
            BlocProvider<CheckOutCubit>(
              create: (_) => CheckOutCubit(
                CheckOutVehicle(repository),
                repository,
                searchDebounce: Duration.zero,
              ),
            ),
            BlocProvider<CheckOutFlowCubit>(
              create: (context) => _flowFor(
                context.read<CheckOutCubit>(),
                isOnline: () => !offline,
                isLotAdmin: () =>
                    role != null && roles.resolve() == UserRole.admin,
              ),
            ),
            BlocProvider<DashboardCubit>(
              create: (_) => DashboardCubit(occupancy),
            ),
            BlocProvider<NotificationsCubit>.value(value: notificationsCubit),
            if (offline)
              BlocProvider<ConnectivityCubit>(
                lazy: false,
                create: (_) {
                  final cubit = ConnectivityCubit(_OfflineConnectivity());
                  unawaited(cubit.start());
                  return cubit;
                },
              ),
          ],
          child: CheckOutPage(
            initialQuery: initialQuery,
            scanPlate: initialScan,
            scanQr: scanQr,
            capture: capture,
            receiptPrinting: printing,
            onOpenEvidence: evidence == null
                ? null
                : (context, sessionId, plate) => showSessionEvidence(
                    context,
                    sessionId: sessionId,
                    plate: plate,
                    loader: SessionEvidenceLoader(evidence),
                  ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await notificationsCubit.start(1);
  }

  void useSmallPhone(WidgetTester tester, {required double textScale}) {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets(
    'Success: with large text the search bar makes room for the list',
    (tester) async {
      useSmallPhone(tester, textScale: 2);
      await pumpPage(tester);
      expect(tester.takeException(), isNull);
      final search = find.byType(EditableText);
      expect(search.hitTestable(), findsOneWidget);

      final before = tester.getSize(find.byType(ListView)).height;
      await tester.dragFrom(const Offset(180, 400), const Offset(0, -500));
      await tester.pumpAndSettle();

      expect(
        tester.getSize(find.byType(ListView)).height,
        greaterThan(before + 100),
      );
      expect(search.hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Success: with the usual text the search bar stays in place', (
    tester,
  ) async {
    useSmallPhone(tester, textScale: 1);
    await pumpPage(tester);

    await tester.dragFrom(const Offset(180, 500), const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(find.byType(EditableText).hitTestable(), findsOneWidget);
  });

  testWidgets('offline: the payment dialog warns the charge will be queued', (
    tester,
  ) async {
    await pumpPage(tester, offline: true);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('checkout_offline_hint')), findsOneWidget);
    expect(find.textContaining('Sin conexión'), findsWidgets);
  });

  testWidgets('online: the payment dialog has no offline hint', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('checkout_offline_hint')), findsNothing);
  });

  testWidgets('a queued charge says it was saved offline, not done', (
    tester,
  ) async {
    await pumpPage(tester, receiptPending: true);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Cobro de ABC123 guardado sin conexión; se enviará al volver la red.',
      ),
      findsWidgets,
    );
  });

  testWidgets('Success: a paid session shows the paid-online chip', (
    tester,
  ) async {
    await pumpPage(tester, firstOnlinePaid: 6000);

    expect(find.text('Pagado en línea'), findsOneWidget);
  });

  testWidgets('Success: renders the open sessions list resolved to plates', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('XYZ999'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Cobrar'), findsNWidgets(2));
    expect(find.text('Buscar por placa'), findsOneWidget);
    // Sessions entered in 2026-01 are long stays by the test clock.
    expect(find.text('Más de 24 h'), findsNWidgets(2));
    expect(find.textContaining('h'), findsWidgets);
  });

  testWidgets('Success: an open session with photos opens its evidence', (
    tester,
  ) async {
    final evidence = FakeSessionEvidenceRepository();
    await pumpPage(tester, evidence: evidence);

    expect(find.text('Evidencias (2)'), findsOneWidget);
    await tester.tap(find.text('Evidencias (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Evidencias de ABC123'), findsOneWidget);
    expect(evidence.calls, 1);
  });

  testWidgets('Success: searching filters the list through the cubit', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pumpAndSettle();

    expect(find.text('ABC123'), findsNothing);
    expect(find.text('XYZ999'), findsOneWidget);
  });

  testWidgets('Success: a closed session refreshes the vehicles-inside count', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(find.text('Ver recibo'), findsOneWidget);
    expect(occupancy.occupancyCalls, 1);
  });

  testWidgets(
    'Failure: a failed check-out keeps the list and shows a SnackBar',
    (tester) async {
      await pumpPage(tester);
      repository.checkOutError = const ValidationFailure(
        'Session already closed',
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(find.text('Session already closed'), findsOneWidget);
      expect(find.text('ABC123'), findsOneWidget);
      expect(occupancy.occupancyCalls, 0);
    },
  );

  testWidgets('Success: lost ticket charges the full rate with a reason', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ticket perdido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ticket perdido'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Motivo (ticket perdido)'),
      'cliente sin ticket',
    );
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(repository.lastLostTicket, isTrue);
    expect(repository.lastLostTicketReason, 'cliente sin ticket');
  });

  testWidgets('Failure: a lost ticket without a reason is not submitted', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ticket perdido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ticket perdido'));
    await tester.pumpAndSettle();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(find.text('Indica el motivo del ticket perdido'), findsOneWidget);
    expect(repository.lastLostTicket, isNull);
  });

  testWidgets(
    'Security: a broken occupancy source cannot break the receipt flow',
    (tester) async {
      await pumpPage(tester);
      occupancy.listError = const NetworkFailure('offline');

      await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(find.text('Ver recibo'), findsOneWidget);
      expect(occupancy.occupancyCalls, 1);
    },
  );

  testWidgets('Success: the checkout dialog shows the estimated fare', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(find.text('Total a cobrar'), findsOneWidget);
    expect(find.text(r'$5.000'), findsOneWidget);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
  });

  testWidgets('Failure: a broken preview still opens the payment dialog', (
    tester,
  ) async {
    await pumpPage(tester);
    repository.previewError = const NetworkFailure('offline');

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(find.text('No se pudo calcular la tarifa'), findsOneWidget);
    expect(find.text('Efectivo'), findsOneWidget);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
  });

  PaymentMethod selectedMethod(WidgetTester tester) {
    const labels = {
      PaymentMethod.cash: 'Efectivo',
      PaymentMethod.card: 'Tarjeta',
      PaymentMethod.transfer: 'Transferencia',
      PaymentMethod.monthlyPass: 'Mensualidad',
    };
    for (final entry in labels.entries) {
      final chip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text(entry.value),
          matching: find.byType(ChoiceChip),
        ),
      );
      if (chip.selected) {
        return entry.key;
      }
    }
    fail('no payment method is selected');
  }

  testWidgets('Success: the last payment method is preselected', (
    tester,
  ) async {
    final store = FakeKeyValueStore()
      ..values['preferences/last_payment_method'] = 'card';
    serviceLocator.registerSingleton<KeyValueStore>(store);
    addTearDown(serviceLocator.reset);

    await pumpPage(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(selectedMethod(tester), PaymentMethod.card);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
  });

  for (final (name, role, lotRole, allowed) in [
    ('an operator', UserRole.operator, 'operator', false),
    (
      'a global admin who is an operator here',
      UserRole.admin,
      'operator',
      false,
    ),
    ('an admin of the lot', UserRole.operator, 'admin', true),
  ]) {
    testWidgets('Security: exempt for $name: $allowed', (tester) async {
      await pumpPage(tester, role: role, lotRole: lotRole);
      await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
      await tester.pumpAndSettle();

      final chip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('Exento'),
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(chip.onSelected != null, allowed);

      await tester.tap(_confirm);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('Success: a completed check-out remembers the method', (
    tester,
  ) async {
    final store = FakeKeyValueStore();
    serviceLocator.registerSingleton<KeyValueStore>(store);
    addTearDown(serviceLocator.reset);

    await pumpPage(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Transferencia'));
    await tester.pumpAndSettle();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(store.values['preferences/last_payment_method'], 'transfer');
  });

  testWidgets('Security: no remembered monthly pass is reused without one', (
    tester,
  ) async {
    final store = FakeKeyValueStore()
      ..values['preferences/last_payment_method'] = 'monthly_pass';
    serviceLocator.registerSingleton<KeyValueStore>(store);
    addTearDown(serviceLocator.reset);

    await pumpPage(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(selectedMethod(tester), PaymentMethod.cash);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
  });

  testWidgets('Success: a pass-covered session preselects the pass', (
    tester,
  ) async {
    await pumpPage(tester);
    repository.hasPass = true;

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(selectedMethod(tester), PaymentMethod.monthlyPass);
    expect(find.textContaining('sin cobro'), findsOneWidget);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
  });

  testWidgets('Success: Nuevo cobro clears the search for the next car', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.enterText(find.byType(TextField).first, 'XYZ');
    await tester.pumpAndSettle();
    expect(find.text('ABC123'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar'));
    await tester.pumpAndSettle();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nuevo cobro'));
    await tester.pumpAndSettle();

    // Dialog closed, query cleared and the cursor is ready for the next plate.
    expect(find.text('Nuevo cobro'), findsNothing);
    expect(find.text('ABC123'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, isEmpty);
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('Success: an initial plate arrives filtered and prefilled', (
    tester,
  ) async {
    await pumpPage(tester, initialQuery: 'XYZ');

    expect(find.text('ABC123'), findsNothing);
    expect(find.text('XYZ999'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'XYZ',
    );
  });

  testWidgets('Success: a car with an active pass is flagged in the list', (
    tester,
  ) async {
    await pumpPage(tester, firstHasPass: true);

    expect(find.text('Mensualidad'), findsOneWidget);
  });

  testWidgets('Success: no match offers to clear the search', (tester) async {
    await pumpPage(tester);

    await tester.enterText(find.byType(TextField).first, 'QQQ');
    await tester.pumpAndSettle();
    expect(find.textContaining('Ninguna placa'), findsOneWidget);
    expect(find.text('Limpiar búsqueda'), findsOneWidget);

    await tester.tap(find.text('Limpiar búsqueda'));
    await tester.pumpAndSettle();

    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('XYZ999'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
  });

  testWidgets('Success: scanning a receipt QR opens its check-out', (
    tester,
  ) async {
    await pumpPage(tester, scanQr: (_) async => 'XYZ999');

    await tester.tap(find.byTooltip('Escanear el QR del recibo'));
    await tester.pumpAndSettle();

    expect(find.textContaining('XYZ999'), findsWidgets);
    expect(find.text('Efectivo'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
  });

  testWidgets('Failure: an unreadable QR explains itself', (tester) async {
    await pumpPage(tester, scanQr: (_) async => 'https://example.com/menu');

    await tester.tap(find.byTooltip('Escanear el QR del recibo'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo leer el código QR'), findsOneWidget);
  });

  testWidgets('Success: a USB reader types the plate and Enter charges it', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.enterText(find.byType(TextField).first, 'xyz999');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('Efectivo'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
  });

  testWidgets('Failure: a plate without an open session is reported', (
    tester,
  ) async {
    await pumpPage(tester, scanQr: (_) async => 'NOPE01');

    await tester.tap(find.byTooltip('Escanear el QR del recibo'));
    await tester.pumpAndSettle();

    expect(find.text('No hay una sesión abierta para NOPE01'), findsOneWidget);
  });

  testWidgets('Success: a scanned plate opens its check-out on arrival', (
    tester,
  ) async {
    await pumpPage(tester, initialScan: 'XYZ999');
    await tester.pumpAndSettle();

    expect(find.textContaining('XYZ999'), findsWidgets);
    expect(find.text('Efectivo'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
  });

  testWidgets('Success: an admin can reprint an entry ticket', (tester) async {
    await pumpPage(tester, role: UserRole.admin);

    expect(find.byTooltip('Reimprimir recibo de entrada'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Reimprimir recibo de entrada').first);
    await tester.pumpAndSettle();

    expect(find.byType(QrCode), findsOneWidget);
    expect(find.text('Imprimir'), findsOneWidget);
    expect(find.textContaining('2 fotos'), findsOneWidget);

    // The ticket dialog scrolls on short screens; close it programmatically.
    Navigator.of(tester.element(find.byType(QrCode))).pop();
    await tester.pumpAndSettle();
  });

  testWidgets('Security: operators do not get the reprint action', (
    tester,
  ) async {
    await pumpPage(tester, role: UserRole.operator);

    expect(find.byTooltip('Reimprimir recibo de entrada'), findsNothing);
  });

  testWidgets(
    'Security: a profile admin who is operator in this lot gets no reprint',
    (tester) async {
      await pumpPage(tester, role: UserRole.admin, lotRole: 'operator');

      expect(find.byTooltip('Reimprimir recibo de entrada'), findsNothing);
    },
  );

  testWidgets('A11y: the admin row fits a phone width', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await pumpPage(tester, role: UserRole.admin);

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Reimprimir recibo de entrada'), findsNWidgets(2));
  });

  testWidgets('Success: the filter bar counts the vehicles inside', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.textContaining('dentro'), findsOneWidget);
    expect(find.byType(FilterBar), findsOneWidget);
  });

  testWidgets('Success: an empty lot explains the next step', (tester) async {
    await pumpPage(tester, empty: true);

    expect(find.text('Parqueadero vacío'), findsOneWidget);
    expect(find.text('Registrar entrada'), findsOneWidget);
  });

  testWidgets('Success: a car that left its keys is flagged', (tester) async {
    await pumpPage(tester);

    expect(find.text('Llaves'), findsOneWidget);
  });

  testWidgets('Success: the dialog explains the billed hours', (tester) async {
    await pumpPage(tester);
    repository.previewToReturn = const CheckOutPreview(
      sessionId: 1,
      amount: 22000,
      elapsedSeconds: 3900,
      dayHours: 2,
      nightHours: 1,
      days: 1,
      hourlyRate: 2000,
      nightlyRate: 8000,
      dailyRate: 30000,
      dailyCapApplied: true,
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();

    expect(find.text('Tiempo: 1 h 5 min'), findsOneWidget);
    expect(find.text('2 h × \$2.000 (día)'), findsOneWidget);
    expect(find.text('1 h × \$8.000 (noche)'), findsOneWidget);
    expect(find.text('Tope diario aplicado (\$30.000)'), findsOneWidget);
    expect(find.text('\$22.000'), findsOneWidget);
  });

  testWidgets('Success: the on-screen keypad fills the search', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byTooltip('Teclado en pantalla'));
    await tester.pumpAndSettle();
    for (final key in ['A', 'B', 'C', '1', '2', '3']) {
      await tester.tap(find.widgetWithText(OutlinedButton, key));
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('ABC123'), findsWidgets);
  });

  testWidgets('Success: another device activity refreshes the list', (
    tester,
  ) async {
    await pumpPage(tester);
    final before = repository.listCalls;

    notifications.incoming.add(
      AppNotification(
        id: 51,
        type: 'check_in',
        title: 'Entrada registrada',
        body: 'Ana registró el ingreso de ABC123',
        createdAt: DateTime.now(),
        data: const {
          'action': 'check_in',
          'session_id': 12,
          'plate': 'ABC123',
          'actor_name': 'Ana',
        },
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(repository.listCalls, greaterThan(before));
  });

  testWidgets('Success: a card payment asks debit or credit', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tarjeta'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Crédito'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crédito'));
    await tester.pump();
    await tester.tap(_confirm);
    await tester.pumpAndSettle();

    expect(repository.lastCardType, 'credit');
  });

  group('charge with the list down', () {
    Future<void> scanAndCharge(WidgetTester tester, {Failure? error}) async {
      await pumpPage(tester, listDown: true, scanQr: (_) async => 'XYZ999');
      repository.checkOutError = error;
      await tester.tap(find.byTooltip('Escanear el QR del recibo'));
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
    }

    testWidgets('Success: a scanned plate is charged', (tester) async {
      await scanAndCharge(tester);

      expect(find.text('Ver recibo'), findsOneWidget);
    });

    testWidgets('Failure: a rejected charge is explained', (tester) async {
      await scanAndCharge(
        tester,
        error: const ValidationFailure('Session already closed'),
      );

      expect(find.text('Session already closed'), findsOneWidget);
    });
  });

  group('charge flow feedback', () {
    testWidgets('Success: the opening row shows progress and is disabled', (
      tester,
    ) async {
      await pumpPage(tester);
      repository.previewGate = Completer<void>();

      await tester.tap(find.byKey(const ValueKey('check_out_charge_1')));
      await tester.pump();

      final busy = find.byKey(const ValueKey('check_out_charge_1'));
      expect(
        find.descendant(
          of: busy,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(busy).onPressed, isNull);
      // The other row keeps its label.
      expect(find.widgetWithText(FilledButton, 'Cobrar'), findsOneWidget);

      repository.previewGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Efectivo'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Cobrar'), findsNWidgets(2));
    });

    testWidgets('Failure: a second tap while opening does not stack dialogs', (
      tester,
    ) async {
      await pumpPage(tester);
      repository.previewGate = Completer<void>();

      await tester.tap(find.byKey(const ValueKey('check_out_charge_1')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('check_out_charge_2')));
      await tester.enterText(find.byType(TextField).first, 'xyz999');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      repository.previewGate!.complete();
      await tester.pumpAndSettle();

      expect(repository.previewCalls, 1);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    });

    testWidgets('Success: tapping anywhere on the row opens the charge', (
      tester,
    ) async {
      await pumpPage(tester);

      await tester.tap(find.text('XYZ999'));
      await tester.pumpAndSettle();

      expect(find.textContaining('XYZ999'), findsWidgets);
      expect(find.text('Efectivo'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
    });

    testWidgets('A11y: the reprint action is a labelled 48 dp target', (
      tester,
    ) async {
      await pumpPage(tester, role: UserRole.admin);

      expect(
        find.widgetWithIcon(AppIconButton, Icons.receipt_long_outlined),
        findsNWidgets(2),
      );
      final qr = tester.getSize(find.byTooltip('Escanear el QR del recibo'));
      expect(qr.width, greaterThanOrEqualTo(48));
      expect(qr.height, greaterThanOrEqualTo(48));
      final size = tester.getSize(
        find.byTooltip('Reimprimir recibo de entrada').first,
      );
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });

  group('fiscal issuance', () {
    testWidgets('issues the document after a successful check-out', (
      tester,
    ) async {
      final invoicing = FakeInvoicingRepository();
      serviceLocator.registerSingleton<InvoicingRepository>(invoicing);
      serviceLocator.registerSingleton<IssueFiscalDocument>(
        IssueFiscalDocument(invoicing),
      );
      addTearDown(serviceLocator.reset);
      await pumpPage(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(invoicing.issueCalls, 1);
      await tester.tap(find.text('Ver recibo'));
      await tester.pumpAndSettle();
      expect(find.text('SETP7'), findsOneWidget);
      expect(find.text('Documento electrónico en proceso'), findsOneWidget);
    });

    testWidgets('an issuance failure does not break the receipt', (
      tester,
    ) async {
      final invoicing = FakeInvoicingRepository()
        ..writeError = const ValidationFailure(
          'FiscalResolutionMissingError',
          'FiscalResolutionMissingError',
        );
      serviceLocator.registerSingleton<InvoicingRepository>(invoicing);
      serviceLocator.registerSingleton<IssueFiscalDocument>(
        IssueFiscalDocument(invoicing),
      );
      addTearDown(serviceLocator.reset);
      await pumpPage(tester);

      await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(invoicing.issueCalls, 1);
      expect(find.text('SETP7'), findsNothing);
      expect(find.text('Ver recibo'), findsOneWidget);
      // On request and without customer data no document was due.
      expect(find.byKey(const Key('fiscal_retry')), findsNothing);
    });

    group('that failed with customer data', () {
      late FakeInvoicingRepository invoicing;
      late _FakePrinter printer;

      Future<void> charge(WidgetTester tester, {bool queued = false}) async {
        // Tall enough for the settlement with the customer form open.
        tester.view
          ..physicalSize = const Size(900, 1800)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        invoicing = FakeInvoicingRepository()
          ..issued = sampleInvoice
          ..writeError = const NetworkFailure('timeout');
        printer = _FakePrinter();
        serviceLocator
          ..registerSingleton<InvoicingRepository>(invoicing)
          ..registerSingleton<IssueFiscalDocument>(
            IssueFiscalDocument(invoicing),
          );
        addTearDown(serviceLocator.reset);
        await pumpPage(
          tester,
          receiptPending: queued,
          printing: ReceiptPrinting(printer: printer, scanner: _NoBluetooth()),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Cobrar').first);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('fiscal_customer_toggle')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('fiscal_doc_number')),
          '12345',
        );
        await tester.enterText(find.byKey(const Key('fiscal_name')), 'Ana');
        await tester.pumpAndSettle();
        await tester.tap(_confirm);
        await tester.pumpAndSettle();
      }

      final retry = find.byKey(const Key('fiscal_retry'));

      Future<void> printPdf(WidgetTester tester) async {
        await tester.tap(find.text('Imprimir'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Impresora del sistema (PDF)'));
        await tester.pumpAndSettle();
      }

      testWidgets('Success: a retry puts the number on the receipt', (
        tester,
      ) async {
        await charge(tester);
        expect(find.textContaining('El cobro está guardado'), findsOneWidget);
        expect(find.textContaining('CC 12345 · Ana'), findsOneWidget);

        invoicing.writeError = null;
        await tester.tap(retry);
        await tester.pumpAndSettle();

        expect(find.text('Documento creado: FE8'), findsOneWidget);
        expect(invoicing.issueCalls, 2);
        expect(invoicing.lastCustomer?.documentNumber, '12345');

        await tester.tap(find.text('Ver recibo'));
        await tester.pumpAndSettle();
        expect(find.text('FE8'), findsOneWidget);
      });

      testWidgets('Success: the full receipt keeps the notice and its retry', (
        tester,
      ) async {
        await charge(tester);
        await tester.tap(find.text('Ver recibo'));
        await tester.pumpAndSettle();
        expect(find.textContaining('El cobro está guardado'), findsOneWidget);

        invoicing.writeError = null;
        await tester.ensureVisible(retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();

        expect(find.text('FE8'), findsOneWidget);
      });

      testWidgets('Security: printing keeps the notice out of the paper', (
        tester,
      ) async {
        await charge(tester);
        await printPdf(tester);

        expect(printer.printed.single.fiscalNumber, isNull);
        expect(printer.printed.single.fiscalPending, isFalse);

        // Back on screen: the typed data is not lost by printing.
        invoicing.writeError = null;
        await tester.tap(retry);
        await tester.pumpAndSettle();
        await printPdf(tester);

        expect(printer.printed.last.fiscalNumber, 'FE8');
      });

      testWidgets('Failure: a queued charge explains what to do later', (
        tester,
      ) async {
        await charge(tester, queued: true);

        expect(
          find.textContaining('Cuando el cobro se sincronice'),
          findsOneWidget,
        );
        expect(find.textContaining('CC 12345 · Ana'), findsOneWidget);
        expect(retry, findsNothing);
        expect(invoicing.issueCalls, 0);
      });
    });
  });

  group('exit photos', () {
    late _FakeExitEvidence evidence;
    late _FakeCapture capture;

    setUp(() {
      evidence = _FakeExitEvidence();
      capture = _FakeCapture();
      serviceLocator.registerSingleton<AttachExitEvidence>(
        AttachExitEvidence(evidence),
      );
      addTearDown(serviceLocator.reset);
    });

    Future<void> chargeWithPhoto(WidgetTester tester, int sessionId) async {
      await tester.tap(find.byKey(ValueKey('check_out_charge_$sessionId')));
      await tester.pumpAndSettle();
      final add = find.byKey(const Key('damage_add_exit_photo'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
    }

    testWidgets('Failure: a photo over the limit does not hide the receipt', (
      tester,
    ) async {
      await pumpPage(tester, capture: capture);
      capture.bytes = Uint8List(5 * 1024 * 1024 + testPng.length)
        ..setAll(0, testPng);

      await chargeWithPhoto(tester, 1);

      expect(find.text('Ver recibo'), findsOneWidget);
      expect(
        find.text('No se pudieron guardar las fotos de salida'),
        findsOneWidget,
      );
      expect(evidence.uploads, isEmpty);
    });

    testWidgets('Failure: an unexpected upload error does not hide the '
        'receipt', (tester) async {
      await pumpPage(tester, capture: capture);
      evidence.error = StateError('disk');

      await chargeWithPhoto(tester, 1);

      expect(find.text('Ver recibo'), findsOneWidget);
      expect(
        find.text('No se pudieron guardar las fotos de salida'),
        findsOneWidget,
      );
    });

    testWidgets('Failure: a camera that does not open is explained and the '
        'charge goes on', (tester) async {
      await pumpPage(tester, capture: capture);
      capture.error = PlatformException(code: 'camera_access_denied');

      await tester.tap(find.byKey(const ValueKey('check_out_charge_1')));
      await tester.pumpAndSettle();
      final add = find.byKey(const Key('damage_add_exit_photo'));
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(
        find.text('No se pudo abrir la cámara. Revisa el permiso.'),
        findsOneWidget,
      );

      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(find.text('Ver recibo'), findsOneWidget);
    });

    /// `newClientRef()` starts with the microseconds it was created at.
    int createdAt(String clientRef) => int.parse(clientRef.split('-').first);

    testWidgets('Security: a failed check-out does not lend its upload '
        'reference to another session', (tester) async {
      await pumpPage(tester, capture: capture);
      repository.checkOutError = const ValidationFailure('rejected');
      await chargeWithPhoto(tester, 1);
      final failedAt = DateTime.now().microsecondsSinceEpoch;
      repository.checkOutError = null;

      await chargeWithPhoto(tester, 2);

      expect(evidence.uploads.single.sessionId, 2);
      expect(
        createdAt(evidence.uploads.single.clientRef),
        greaterThanOrEqualTo(failedAt),
      );
    });

    testWidgets('Success: a retry of the same session keeps its upload '
        'reference', (tester) async {
      await pumpPage(tester, capture: capture);
      repository.checkOutError = const ValidationFailure('rejected');
      await chargeWithPhoto(tester, 1);
      final failedAt = DateTime.now().microsecondsSinceEpoch;
      repository.checkOutError = null;

      await chargeWithPhoto(tester, 1);

      expect(evidence.uploads.single.sessionId, 1);
      expect(
        createdAt(evidence.uploads.single.clientRef),
        lessThanOrEqualTo(failedAt),
      );
    });
  });
}
