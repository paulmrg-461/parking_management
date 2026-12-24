import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/widgets/skeleton.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/evidence/application/session_evidence_loader.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/vehicle_history/application/vehicle_history_cubit.dart';
import 'package:parking_management/features/vehicle_history/domain/entities/vehicle_history.dart';
import 'package:parking_management/features/vehicle_history/presentation/vehicle_history_page.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_session_evidence_repository.dart';
import '../../../helpers/fake_vehicle_history_repository.dart';
import '../../../helpers/test_app.dart';

void main() {
  group('issuing the invoice of a past session', () {
    late FakeInvoicingRepository invoicing;

    Future<void> openForm(WidgetTester tester) async {
      invoicing = FakeInvoicingRepository();
      final cubit = VehicleHistoryCubit(
        FakeVehicleHistoryRepository(history: sampleHistory()),
        invoicing: invoicing,
        issueFiscalDocument: IssueFiscalDocument(invoicing),
      );
      addTearDown(cubit.close);
      await tester.pumpWidget(
        testApp(
          BlocProvider.value(value: cubit, child: const VehicleHistoryPage()),
        ),
      );
      await tester.enterText(find.byType(TextField), 'ABC123');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      final issue = find.byTooltip('Emitir factura electrónica').first;
      await tester.ensureVisible(issue);
      await tester.pumpAndSettle();
      await tester.tap(issue);
      await tester.pumpAndSettle();
    }

    testWidgets('Security: cancelling the form issues nothing', (tester) async {
      await openForm(tester);

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(invoicing.issueCalls, 0);
    });

    testWidgets('Success: confirming without data issues the POS document', (
      tester,
    ) async {
      await openForm(tester);

      await tester.tap(find.byKey(const Key('fiscal_issue_confirm')));
      await tester.pumpAndSettle();

      expect(invoicing.issueCalls, 1);
      expect(find.text('Documento creado: SETP7'), findsOneWidget);
    });

    testWidgets('Failure: an earlier POS document is not taken for the '
        'invoice', (tester) async {
      await openForm(tester);
      await tester.tap(find.byKey(const Key('fiscal_customer_toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('fiscal_doc_number')),
        '12345',
      );
      await tester.enterText(find.byKey(const Key('fiscal_name')), 'Ana');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('fiscal_issue_confirm')));
      await tester.pumpAndSettle();

      expect(find.text('Documento creado: SETP7'), findsNothing);
      expect(
        find.textContaining('SETP7 salió sin los datos del cliente'),
        findsOneWidget,
      );
    });
  });

  testWidgets('Success: searches a plate and renders its timeline', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const VehicleHistoryPage()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'abc 123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('ABC123'), findsNWidgets(2));
    expect(find.text('2'), findsOneWidget);
    expect(find.text('TCK-000002'), findsOneWidget);
    expect(find.text('Tarjeta'), findsOneWidget);
    expect(repository.lookups, ['ABC123']);
  });

  testWidgets('Success: a vehicle that is not inside offers check-in', (
    tester,
  ) async {
    String? requested;
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: VehicleHistoryPage(onCheckIn: (_, plate) => requested = plate),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ABC123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    final action = find.text('Registrar entrada');
    expect(action, findsOneWidget);
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    expect(requested, 'ABC123');
  });

  testWidgets('Security: a vehicle already inside does not offer check-in', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(
      history: sampleHistory(withOpenSession: true),
    );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const VehicleHistoryPage()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ABC123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Registrar entrada'), findsNothing);
  });

  testWidgets('Success: a session with evidence opens the viewer', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(
      history: sampleHistory(photos: 2),
    );
    final evidence = FakeSessionEvidenceRepository();
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: VehicleHistoryPage(
            evidenceLoader: SessionEvidenceLoader(evidence),
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ABC123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Ver evidencias (2)'), findsOneWidget);
    await tester.ensureVisible(find.text('Ver evidencias (2)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver evidencias (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Evidencias de ABC123'), findsOneWidget);
    expect(evidence.calls, 1);
  });

  testWidgets('Security: a session without evidence hides the viewer action', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const VehicleHistoryPage()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ABC123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.textContaining('Ver evidencias'), findsNothing);
  });

  testWidgets('Failure: an unknown plate shows the localized error', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(
      error: const ValidationFailure(
        'VehicleNotFoundError',
        'VehicleNotFoundError',
      ),
    );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const VehicleHistoryPage()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'ZZZ999');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Vehículo no encontrado'), findsOneWidget);
  });

  testWidgets('Success: notes can be added from the history card', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Agregar nota'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'rayon puerta',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(repository.lastNotes, 'rayon puerta');
    expect(find.text('rayon puerta'), findsOneWidget);
  });

  testWidgets('Security: without a session there is no blacklist action', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bloquear vehículo'), findsNothing);
  });

  testWidgets('Security: a lot admin cannot blacklist a global vehicle', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    final auth = AuthCubit(
      FakeAuthRepository(sessionToRestore: sessionFor(UserRole.admin)),
    );
    addTearDown(auth.close);
    await auth.restore();
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: auth),
            BlocProvider.value(value: cubit),
          ],
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Agregar nota'), findsOneWidget);
    expect(find.text('Bloquear vehículo'), findsNothing);
  });

  testWidgets('Success: a platform admin blocks the vehicle after confirming', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    final auth = AuthCubit(
      FakeAuthRepository(
        sessionToRestore: sessionFor(UserRole.operator, platformAdmin: true),
      ),
    );
    addTearDown(auth.close);
    await auth.restore();
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: auth),
            BlocProvider.value(value: cubit),
          ],
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Bloquear vehículo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bloquear vehículo').last);
    await tester.pumpAndSettle();

    expect(repository.lastBlacklisted, isTrue);
    expect(find.text('Bloqueado'), findsOneWidget);
  });

  testWidgets('Success: sessions are filtered and tagged by site', (
    tester,
  ) async {
    // Tall viewport: the session list is lazy and both tickets plus the
    // header must be built to assert the chips.
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both sites show up as chips, and the filter defaults to all.
    expect(find.text('Central'), findsOneWidget);
    expect(find.text('North'), findsOneWidget);
    expect(find.text('TCK-000002'), findsOneWidget);
    expect(find.text('TCK-000001'), findsOneWidget);

    await tester.tap(find.text('Todas las sedes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('North').last);
    await tester.pumpAndSettle();

    expect(find.text('TCK-000001'), findsOneWidget);
    expect(find.text('TCK-000002'), findsNothing);
  });

  testWidgets('Success: a closed session can reprint its ticket', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final reprint = find.byTooltip('Reimprimir ticket').first;
    await tester.ensureVisible(reprint);
    await tester.pumpAndSettle();
    await tester.tap(reprint);
    await tester.pumpAndSettle();

    expect(find.text('Ver recibo'), findsOneWidget);
    // The summary rebuilds the same numbers as the original receipt.
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.textContaining('7.000'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Success: a customer phone offers the WhatsApp actions', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(
      history: sampleHistory(
        ownerName: 'Paul Realpe',
        ownerPhone: '+57 300 111 2233',
      ),
    );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Propietario: Paul Realpe'), findsOneWidget);
    expect(find.text('+57 300 111 2233'), findsOneWidget);
    expect(find.byTooltip('Enviar recibo por WhatsApp'), findsWidgets);
    expect(find.byTooltip('Editar datos del propietario'), findsOneWidget);
    expect(find.text('Agregar propietario'), findsNothing);
  });

  testWidgets('Success: owner name and phone can be added from history', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Agregar propietario'), findsOneWidget);

    await tester.tap(find.text('Agregar propietario'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('owner_name')), 'Paul Realpe');
    await tester.enterText(
      find.byKey(const Key('owner_phone')),
      '+57 300 111 2233',
    );
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(repository.lastOwnerName, 'Paul Realpe');
    expect(repository.lastOwnerPhone, '+57 300 111 2233');
    expect(find.text('Propietario: Paul Realpe'), findsOneWidget);
  });

  testWidgets('Security: an invalid owner phone is not saved', (tester) async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Agregar propietario'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('owner_phone')), '123');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(
      find.text('Escribe un teléfono válido (7 a 15 dígitos)'),
      findsOneWidget,
    );
    expect(repository.lastOwnerPhone, isNull);
  });

  testWidgets('Success: the owner card edits the saved name and phone', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(
      history: sampleHistory(
        ownerName: 'Paul Realpe',
        ownerPhone: '+57 300 111 2233',
      ),
    );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Editar datos del propietario'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('owner_name')), 'Jimmy Realpe');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    expect(repository.lastOwnerName, 'Jimmy Realpe');
    expect(repository.lastOwnerPhone, '+57 300 111 2233');
    expect(find.text('Propietario: Jimmy Realpe'), findsOneWidget);
  });

  testWidgets('Success: an open session can notify that the car is ready', (
    tester,
  ) async {
    final repository = FakeVehicleHistoryRepository(
      history: VehicleHistory(
        plate: 'ABC123',
        vehicleId: 1,
        categoryName: 'car',
        visits: 1,
        totalSpent: 0,
        openSessions: 1,
        ownerPhone: '+57 300 111 2233',
        sessions: [
          VehicleHistorySession(
            id: 9,
            entryTime: DateTime.utc(2026, 10, 24, 8),
            status: 'open',
          ),
        ],
      ),
    );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const VehicleHistoryPage(initialPlate: 'ABC123'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('Avisar que está listo'), findsOneWidget);
    expect(find.byTooltip('Enviar recibo por WhatsApp'), findsNothing);
  });

  testWidgets('Success: an open session offers to charge it in check-out', (
    tester,
  ) async {
    String? charged;
    final repository = FakeVehicleHistoryRepository(
      history: sampleHistory(withOpenSession: true),
    );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: VehicleHistoryPage(
            initialPlate: 'ABC123',
            onCharge: (_, plate) => charged = plate,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Cobrar en caja'));
    await tester.pumpAndSettle();

    expect(charged, 'ABC123');
  });

  Future<void> pumpOpenWithPhone(WidgetTester tester, {Size? size}) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    final cubit = VehicleHistoryCubit(
      FakeVehicleHistoryRepository(
        history: VehicleHistory(
          plate: 'ABC123',
          vehicleId: 1,
          categoryName: 'car',
          visits: 1,
          totalSpent: 0,
          openSessions: 1,
          ownerPhone: '+57 300 111 2233',
          sessions: [
            VehicleHistorySession(
              id: 9,
              entryTime: DateTime.utc(2026, 10, 24, 8),
              status: 'open',
            ),
          ],
        ),
      ),
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: VehicleHistoryPage(
            initialPlate: 'ABC123',
            onCharge: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('A11y: session actions are 48 dp labelled targets', (
    tester,
  ) async {
    await pumpOpenWithPhone(tester);

    for (final tooltip in ['Cobrar en caja', 'Avisar que está listo']) {
      final size = tester.getSize(find.byTooltip(tooltip));
      expect(size.width, greaterThanOrEqualTo(48), reason: tooltip);
      expect(size.height, greaterThanOrEqualTo(48), reason: tooltip);
    }
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('Failure: the larger actions still fit a 360 dp phone', (
    tester,
  ) async {
    await pumpOpenWithPhone(tester, size: const Size(360, 800));

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Cobrar en caja'), findsOneWidget);
  });
  testWidgets('Loading: the lookup paints a skeleton, not a spinner', (
    tester,
  ) async {
    final gate = Completer<void>();
    final repository = FakeVehicleHistoryRepository(history: sampleHistory())
      ..lookupGate = gate;
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(value: cubit, child: const VehicleHistoryPage()),
      ),
    );

    await tester.enterText(find.byType(TextField), 'abc 123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(find.byType(SkeletonPulse), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('TCK-000002'), findsOneWidget);
  });

  Future<FakeVehicleHistoryRepository> pumpHistory(
    WidgetTester tester,
    VehicleHistory history, {
    Size size = const Size(360, 1200),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = FakeVehicleHistoryRepository(history: history);
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: VehicleHistoryPage(
            initialPlate: history.plate,
            onCheckIn: (_, _) {},
            onCharge: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets('A11y: a closed session with every chip and action fits 360 dp', (
    tester,
  ) async {
    await pumpHistory(tester, sampleHistory(ownerPhone: '+57 300 111 2233'));

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Reimprimir ticket'), findsWidgets);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  testWidgets('Empty: a vehicle without visits explains it and offers entry', (
    tester,
  ) async {
    final history = VehicleHistory(
      plate: 'ZZZ999',
      vehicleId: 5,
      categoryName: 'car',
      visits: 0,
      totalSpent: 0,
      openSessions: 0,
      sessions: const [],
    );
    await pumpHistory(tester, history);

    expect(find.byIcon(Icons.history_toggle_off), findsOneWidget);
    expect(find.text('Registrar entrada'), findsNWidgets(2));
  });

  testWidgets('Success: pulling down re-reads the plate', (tester) async {
    final repository = await pumpHistory(tester, sampleHistory());
    expect(repository.lookups, ['ABC123']);

    await tester.fling(find.byType(ListView).last, const Offset(0, 400), 1000);
    await tester.pumpAndSettle();

    expect(repository.lookups, ['ABC123', 'ABC123']);
  });

  testWidgets('A11y: the search button is named after what it does', (
    tester,
  ) async {
    await pumpHistory(tester, sampleHistory());

    expect(find.byTooltip('Buscar placa'), findsOneWidget);
  });
}
