import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/sync_status_cubit.dart';
import 'package:parking_management/core/money/currency.dart';
import 'package:parking_management/core/money/money.dart';
import 'package:parking_management/core/network/connectivity_cubit.dart';
import 'package:parking_management/core/network/connectivity_service.dart';
import 'package:parking_management/features/shifts/application/shift_cubit.dart';
import 'package:parking_management/features/shifts/presentation/shift_page.dart';

import '../../../helpers/fake_shift_repository.dart';
import '../../../helpers/fake_sync_outbox.dart';
import '../../../helpers/test_app.dart';

void main() {
  testWidgets('Success: opens a shift and shows the reconciliation', (
    tester,
  ) async {
    final repository = FakeShiftRepository();
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No hay turno abierto'), findsOneWidget);
    expect(
      find.text('Cuenta el efectivo con el que inicia la caja.'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextFormField), '10000');
    await tester.tap(find.text('Abrir turno'));
    await tester.pumpAndSettle();

    expect(find.text('Turno abierto'), findsOneWidget);
    expect(find.text('Efectivo esperado'), findsOneWidget);
    expect(find.text('Cerrar turno'), findsOneWidget);
    expect(find.text('Turno abierto correctamente'), findsOneWidget);
  });

  testWidgets('Success: the open shift shows the online sales row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeShiftRepository(
      currentShift: sampleShift(onlineSales: 12000),
    );
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pagos en línea'), findsOneWidget);
    expect(find.text(r'$12.000'), findsWidgets);
  });

  testWidgets('Security: an operator does not see the admin history', (
    tester,
  ) async {
    final repository = FakeShiftRepository(
      historyShifts: [sampleShift(closed: true)],
    );
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Turnos recientes'), findsNothing);
  });

  testWidgets('Success: closing a shift confirms it in a SnackBar', (
    tester,
  ) async {
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno'));
    await tester.pumpAndSettle();
    // Matches the expected cash (opening float + sales), so no mismatch
    // confirmation is involved.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Efectivo contado'),
      '15000',
    );
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(find.text('Turno cerrado correctamente'), findsOneWidget);
    expect(find.text('No hay turno abierto'), findsOneWidget);
  });

  testWidgets('Security: a cash mismatch must be confirmed before closing', (
    tester,
  ) async {
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Efectivo contado'),
      '20000',
    );
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(find.text('El arqueo no cuadra'), findsOneWidget);
    await tester.tap(find.text('Cancelar').last);
    await tester.pumpAndSettle();
    expect(find.text('Cerrar turno'), findsOneWidget);
    expect(repository.currentShift, isNotNull);

    // Confirming the mismatch does close it.
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Efectivo contado'),
      '20000',
    );
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno').last);
    await tester.pumpAndSettle();

    expect(find.text('No hay turno abierto'), findsOneWidget);
  });

  testWidgets('Success: the close dialog shows expected and difference', (
    tester,
  ) async {
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno'));
    await tester.pumpAndSettle();

    // Expected cash is opening float (10.000) + cash sales (5.000).
    expect(find.text('\$15.000'), findsWidgets);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Efectivo contado'),
      '20000',
    );
    await tester.pump();

    expect(find.text('\$5.000'), findsWidgets);
  });

  testWidgets('Success: counting by denomination fills the drawer total', (
    tester,
  ) async {
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Contar efectivo'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cash_qty_5000')), '3');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Usar \$15.000'));
    await tester.pumpAndSettle();

    expect(find.text('\$0'), findsWidgets);

    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(find.text('Turno cerrado correctamente'), findsOneWidget);
  });

  testWidgets('Failure: USD counted cash is read in dollars, not cents', (
    tester,
  ) async {
    Money.configure(Currency.usd);
    addTearDown(() => Money.configure(Currency.cop));
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno'));
    await tester.pumpAndSettle();
    // Expected cash is 15000 minor units = US$150.00.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Efectivo contado'),
      '150',
    );
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(find.text('El arqueo no cuadra'), findsNothing);
    expect(repository.lastCountedCash, 15000);
  });

  group('dialogs on short phones', () {
    Future<void> pumpOpenShift(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cubit = ShiftCubit(
        FakeShiftRepository(currentShift: sampleShift()),
      );
      addTearDown(cubit.close);
      await tester.pumpWidget(
        testApp(
          BlocProvider.value(
            value: cubit,
            child: const ShiftPage(isAdmin: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    TextField fieldLabelled(WidgetTester tester, String label) =>
        tester.widget<TextField>(
          find.descendant(
            of: find.widgetWithText(TextFormField, label),
            matching: find.byType(TextField),
          ),
        );

    testWidgets('Success: the close dialog scrolls and capitalizes notes', (
      tester,
    ) async {
      await pumpOpenShift(tester);
      final close = find.widgetWithText(FilledButton, 'Cerrar turno');
      await tester.ensureVisible(close);
      await tester.pumpAndSettle();

      await tester.tap(close);
      await tester.pumpAndSettle();

      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable,
        isTrue,
      );
      expect(
        fieldLabelled(tester, 'Notas').textCapitalization,
        TextCapitalization.sentences,
      );
    });

    testWidgets('A11y: the cash movement dialog survives the keyboard', (
      tester,
    ) async {
      await pumpOpenShift(tester);
      final withdraw = find.text('Retirar efectivo');
      await tester.ensureVisible(withdraw);
      await tester.pumpAndSettle();
      await tester.tap(withdraw);
      await tester.pumpAndSettle();

      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable,
        isTrue,
      );
      expect(
        fieldLabelled(tester, 'Motivo').textCapitalization,
        TextCapitalization.sentences,
      );
    });

    Future<void> openMovement(WidgetTester tester, String label) async {
      await pumpOpenShift(tester);
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('Failure: a withdrawal above the expected cash is refused', (
      tester,
    ) async {
      await openMovement(tester, 'Retirar efectivo');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Valor'),
        '99999',
      );
      await tester.enterText(find.widgetWithText(TextFormField, 'Motivo'), 'x');
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('supera el efectivo esperado'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('Success: the movement previews the cash left', (tester) async {
      await openMovement(tester, 'Retirar efectivo');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Valor'),
        '5000',
      );
      await tester.pump();

      expect(
        find.textContaining('Efectivo esperado tras el movimiento'),
        findsOneWidget,
      );
      expect(find.textContaining(r'$10.000'), findsWidgets);
    });

    testWidgets('A11y: the close difference spells out shortfall, not color', (
      tester,
    ) async {
      await pumpOpenShift(tester);
      final close = find.widgetWithText(FilledButton, 'Cerrar turno');
      await tester.ensureVisible(close);
      await tester.pumpAndSettle();
      await tester.tap(close);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Efectivo contado'),
        '14000',
      );
      await tester.pump();

      expect(find.textContaining('Faltante'), findsOneWidget);
    });

    testWidgets('Success: expected cash is promoted above the breakdown', (
      tester,
    ) async {
      await pumpOpenShift(tester);

      expect(find.byKey(const Key('shift_expected_hero')), findsOneWidget);
    });
  });

  testWidgets('Success: empty admin history offers to open a shift', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeShiftRepository();
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const ShiftPage(isAdmin: true)),
      ),
    );
    await tester.pumpAndSettle();

    final cta = find.byKey(const Key('shift_history_open_shift'));
    await tester.ensureVisible(cta);
    await tester.pumpAndSettle();
    expect(cta, findsOneWidget);
    expect(tester.widget<FilledButton>(cta).onPressed, isNotNull);
    await tester.tap(cta);
    await tester.pumpAndSettle();
    // The form at the top is now in view.
    expect(find.text('Base inicial'), findsOneWidget);
  });

  testWidgets('Success: empty history with a filter offers to clear it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeShiftRepository();
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await cubit.load(
      admin: true,
      historyFrom: DateTime(2026, 1, 1),
      historyTo: DateTime(2026, 1, 31),
    );
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const ShiftPage(isAdmin: true)),
      ),
    );
    await tester.pumpAndSettle();

    final cta = find.byKey(const Key('shift_history_clear_filter'));
    await tester.ensureVisible(cta);
    await tester.pumpAndSettle();
    await tester.tap(cta);
    await tester.pumpAndSettle();

    expect(cubit.state.historyFrom, isNull);
    expect(cubit.state.historyTo, isNull);
  });

  testWidgets('Security: offline disables opening a shift from empty history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final connectivity = ConnectivityCubit(_OfflineConnectivity());
    addTearDown(connectivity.close);
    await connectivity.start();
    final cubit = ShiftCubit(FakeShiftRepository());
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: cubit),
            BlocProvider.value(value: connectivity),
          ],
          child: const ShiftPage(isAdmin: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cta = find.byKey(const Key('shift_history_open_shift'));
    await tester.ensureVisible(cta);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(cta).onPressed, isNull);
  });

  testWidgets('Success: opening the page shows cash collected elsewhere', (
    tester,
  ) async {
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    repository.currentShift = sampleShift(deposits: 120000);

    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const ShiftPage(isAdmin: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(r'$135.000'), findsOneWidget);
  });

  group('closing with charges still in the queue', () {
    late FakeSyncOutbox outbox;
    late FakeShiftRepository repository;

    Future<void> pumpShift(
      WidgetTester tester, {
      required Future<void> Function() flush,
    }) async {
      repository = FakeShiftRepository(currentShift: sampleShift());
      final cubit = ShiftCubit(repository);
      final sync = SyncStatusCubit(outbox, outbox.remove, flush);
      addTearDown(cubit.close);
      addTearDown(sync.close);
      await sync.load();
      await tester.pumpWidget(
        testApp(
          MultiBlocProvider(
            providers: [
              BlocProvider.value(value: cubit),
              BlocProvider.value(value: sync),
            ],
            child: const ShiftPage(isAdmin: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Cerrar turno'));
      await tester.pumpAndSettle();
    }

    setUp(() async {
      outbox = FakeSyncOutbox();
      await outbox.enqueue(
        PendingMutation(
          entityType: MutationEntity.checkOut,
          operation: MutationOperation.close,
          entityId: 5,
          payloadJson: '{}',
          enqueuedAt: DateTime.utc(2026),
        ),
      );
    });

    testWidgets('Security: it says so before asking for the count', (
      tester,
    ) async {
      await pumpShift(tester, flush: () async {});

      expect(find.text('Hay cobros sin enviar'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repository.currentShift, isNotNull);
      expect(find.text('Efectivo contado'), findsNothing);
    });

    testWidgets('Success: charges sent now are part of the count', (
      tester,
    ) async {
      await pumpShift(
        tester,
        flush: () async {
          await outbox.remove(0);
          repository.currentShift = sampleShift(openingFloat: 12000);
        },
      );

      expect(find.text('Hay cobros sin enviar'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Efectivo contado'),
        '${sampleShift(openingFloat: 12000).expectedCash}',
      );
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
      // Compared with the new total: no difference to confirm.
      expect(find.text('No hay turno abierto'), findsOneWidget);
    });
  });
}

class _OfflineConnectivity implements ConnectivityService {
  @override
  Future<bool> isOnline() async => false;

  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();
}
