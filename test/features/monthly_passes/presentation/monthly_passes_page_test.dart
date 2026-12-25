import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/uninvoiced_payment.dart';
import 'package:parking_management/features/monthly_passes/application/monthly_passes_cubit.dart';
import 'package:parking_management/features/monthly_passes/presentation/monthly_passes_page.dart';
import 'package:parking_management/features/settings/application/branding_cubit.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass_payment.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/pass_renewal_offer_summary.dart';
import 'package:parking_management/features/tariffs/domain/entities/tariff.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';

import '../../../helpers/fake_customer_message_repository.dart';
import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_monthly_pass_repository.dart';
import '../../../helpers/fake_settings_repository.dart';
import '../../../helpers/fake_stored_pass_payments.dart';
import '../../../helpers/fake_tariff_repository.dart';
import '../../../helpers/fake_vehicle_repository.dart';
import '../../../helpers/test_app.dart';

void main() {
  late FakeMonthlyPassRepository repository;

  Future<void> pumpPage(
    WidgetTester tester, {
    Failure? listError,
    String? ownerPhone,
    bool whatsappAuto = false,
    List<Vehicle>? vehicles,
    List<MonthlyPass>? passes,
    List<MonthlyPassPayment>? pending,
    List<Tariff>? tariffs,
    String? ownerName,
    bool passRenewalLinks = false,
    bool onlinePayments = false,
    List<PassRenewalOfferSummary> offers = const [],
    FakeCustomerMessageRepository? messages,
    FakeInvoicingRepository? invoicing,
    FakeStoredPassPayments? stored,
  }) async {
    repository = FakeMonthlyPassRepository()
      ..listError = listError
      ..offers = offers;
    if (passes != null) {
      repository.passes = passes;
    }
    if (pending != null) {
      repository.pending = pending;
    }
    final branding = BrandingCubit(
      FakeParkingSettingsRepository(
        ParkingSettings(
          whatsappAuto: whatsappAuto,
          passRenewalEnabled: passRenewalLinks,
          passRenewalPaymentLinks: passRenewalLinks,
          onlinePaymentsEnabled: onlinePayments || passRenewalLinks,
        ),
      ),
    );
    addTearDown(branding.close);
    await branding.load();
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<MonthlyPassesCubit>(
              create: (_) => MonthlyPassesCubit(
                repository,
                FakeVehicleRepository(
                  vehicles ??
                      [
                        Vehicle(
                          id: 1,
                          plate: 'ABC123',
                          categoryId: 1,
                          ownerPhone: ownerPhone,
                          ownerName: ownerName,
                        ),
                      ],
                ),
                tariffs: tariffs == null
                    ? null
                    : (FakeTariffRepository()..tariffs = tariffs),
                customerMessages: messages,
                invoicing: invoicing,
                storedPayments: stored,
                issueFiscalDocument: invoicing == null
                    ? null
                    : IssueFiscalDocument(invoicing),
              ),
            ),
            BlocProvider<BrandingCubit>.value(value: branding),
          ],
          child: const MonthlyPassesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Success: renders passes with plates, es_CO dates and COP', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('Mensualidades'), findsOneWidget);
    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('1/1/2026 – 31/1/2026 · \$100.000'), findsOneWidget);
    // The sample pass ended in January, so it is shown as expired.
    expect(find.text('Vencida'), findsOneWidget);
  });

  testWidgets('Failure: a failed toggle keeps the list and shows a SnackBar', (
    tester,
  ) async {
    await pumpPage(tester);
    repository.writeError = const ValidationFailure('Pass expired');

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Pass expired'), findsOneWidget);
    expect(find.text('ABC123'), findsOneWidget);
  });

  testWidgets('Success: deactivation can be undone', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();

    expect(repository.updates.map((u) => u.active), [false, true]);
  });

  testWidgets(
    'Security: delete asks for confirmation before calling the cubit',
    (tester) async {
      await pumpPage(tester);

      await tester.tap(find.byTooltip('Eliminar mensualidad de ABC123'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(repository.deleted, isEmpty);

      await tester.tap(find.byTooltip('Eliminar mensualidad de ABC123'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
      await tester.pumpAndSettle();
      expect(repository.deleted, [1]);
    },
  );

  testWidgets('Failure: create requires dates and a positive amount', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.byTooltip('Agregar mensualidad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();

    expect(find.text('Campo obligatorio'), findsNWidgets(2));
    expect(find.text('Ingresa un valor mayor a 0'), findsOneWidget);
    expect(repository.created, isNull);
  });

  testWidgets('Failure: load error shows retry', (tester) async {
    await pumpPage(tester, listError: const NetworkFailure());
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('A11y: tooltips, 48dp targets and contrast', (tester) async {
    await pumpPage(tester);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  testWidgets(
    'Success: a pass with a customer phone offers the WhatsApp notice',
    (tester) async {
      await pumpPage(tester, ownerPhone: '+57 300 111 2233');

      expect(find.byTooltip('Avisar por WhatsApp'), findsOneWidget);
    },
  );

  testWidgets('Success: the pass shows the owner name when known', (
    tester,
  ) async {
    await pumpPage(tester, ownerName: 'Paul Realpe');

    expect(find.text('Propietario: Paul Realpe'), findsOneWidget);
  });

  testWidgets('Security: no phone means no WhatsApp action', (tester) async {
    await pumpPage(tester);

    expect(find.byTooltip('Avisar por WhatsApp'), findsNothing);
  });

  testWidgets('Success: automated mode queues the reminder instead of wa.me', (
    tester,
  ) async {
    final messages = FakeCustomerMessageRepository();

    await pumpPage(
      tester,
      ownerPhone: '+57 300 111 2233',
      whatsappAuto: true,
      messages: messages,
    );

    await tester.tap(find.byTooltip('Avisar por WhatsApp'));
    await tester.pumpAndSettle();

    expect(messages.sent, hasLength(1));
    expect(messages.sent.single.template, 'pass_expiry');
    expect(messages.sent.single.params.first, 'ABC123');
    expect(find.text('Mensaje en cola de WhatsApp'), findsOneWidget);
  });

  testWidgets('Success: the plate search narrows the passes', (tester) async {
    await pumpPage(
      tester,
      vehicles: const [
        Vehicle(id: 1, plate: 'ABC123', categoryId: 1),
        Vehicle(id: 2, plate: 'XYZ999', categoryId: 1),
      ],
      passes: [
        samplePass,
        MonthlyPass(
          id: 2,
          vehicleId: 2,
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 1, 31),
          amount: 100000,
        ),
      ],
    );

    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pumpAndSettle();

    expect(find.text('ABC123'), findsNothing);
    expect(find.text('XYZ999'), findsOneWidget);
  });

  testWidgets('Success: the owner search matches names and phones', (
    tester,
  ) async {
    await pumpPage(tester, ownerName: 'Juan Perez', ownerPhone: '3001112233');

    await tester.enterText(find.byType(TextField), 'juan');
    await tester.pumpAndSettle();
    expect(find.text('ABC123'), findsWidgets);

    await tester.enterText(find.byType(TextField), '300111');
    await tester.pumpAndSettle();
    expect(find.text('ABC123'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('ABC123'), findsNothing);
  });

  testWidgets('Success: the monthly tariff prefills the new pass amount', (
    tester,
  ) async {
    await pumpPage(
      tester,
      tariffs: const [
        Tariff(id: 9, categoryId: 1, type: TariffType.monthly, amount: 120000),
      ],
    );

    await tester.tap(find.byTooltip('Agregar mensualidad'));
    await tester.pumpAndSettle();

    final amount = tester.widget<TextFormField>(
      find.byKey(const Key('monthly_pass_amount')),
    );
    expect(amount.controller?.text, '120000');
  });

  testWidgets('Success: the active filter hides expired passes', (
    tester,
  ) async {
    final now = DateTime.now();
    await pumpPage(
      tester,
      vehicles: const [
        Vehicle(id: 1, plate: 'ABC123', categoryId: 1),
        Vehicle(id: 2, plate: 'XYZ999', categoryId: 1),
      ],
      passes: [
        samplePass,
        MonthlyPass(
          id: 2,
          vehicleId: 2,
          startDate: now.subtract(const Duration(days: 2)),
          endDate: now.add(const Duration(days: 20)),
          amount: 100000,
        ),
      ],
    );

    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('XYZ999'), findsOneWidget);

    await tester.tap(find.text('Solo vigentes'));
    await tester.pumpAndSettle();

    expect(find.text('ABC123'), findsNothing);
    expect(find.text('XYZ999'), findsOneWidget);
    expect(find.text('1 mensualidades'), findsOneWidget);
  });

  testWidgets('Success: pending payments are summarized', (tester) async {
    await pumpPage(tester, pending: [samplePayment]);

    expect(find.text('Pagos pendientes'), findsWidgets);
    expect(find.text('1'), findsWidgets);
    expect(find.text('\$100.000'), findsWidgets);
  });

  testWidgets('Failure: a search with no matches explains itself', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.enterText(find.byType(TextField), 'QQQ');
    await tester.pumpAndSettle();

    expect(find.text('Ninguna mensualidad coincide con «QQQ»'), findsOneWidget);
  });

  testWidgets('Success: collecting a pending payment is confirmed', (
    tester,
  ) async {
    await pumpPage(tester, pending: [samplePayment]);

    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();

    expect(find.text('Pago de mensualidad registrado'), findsOneWidget);
    expect(repository.paid, [7]);
  });

  group('a payment that had been collected', () {
    Future<void> collectAgain(
      WidgetTester tester, {
      FakeInvoicingRepository? invoicing,
    }) async {
      await pumpPage(
        tester,
        pending: [samplePayment],
        invoicing: invoicing,
        stored: FakeStoredPassPayments(),
      );
      repository.writeError = const ValidationFailure(
        'paid',
        'PaymentAlreadyProcessedError',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Cobrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transferencia'));
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
    }

    testWidgets('Success: tells what was recorded', (tester) async {
      await collectAgain(tester);

      expect(find.text('El pago ya había quedado registrado'), findsOneWidget);
      expect(
        find.text(r'El primer intento sí se guardó: $100.000, Efectivo.'),
        findsOneWidget,
      );
      expect(
        find.text('Lo que cambiaste después no se guardó.'),
        findsOneWidget,
      );
      expect(find.text('Pago de mensualidad registrado'), findsNothing);
      expect(find.text('Este pago ya fue procesado'), findsNothing);
      expect(find.text('Emitir factura electrónica'), findsNothing);
    });

    testWidgets('Success: its invoice can be issued from there', (
      tester,
    ) async {
      final invoicing = FakeInvoicingRepository()..issued = sampleInvoice;
      await collectAgain(tester, invoicing: invoicing);
      expect(invoicing.issueCalls, 0, reason: 'not without being asked');

      await tester.tap(find.byKey(const Key('already_stored_open')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fiscal_customer_toggle')), findsOneWidget);
    });
  });

  group('the invoice of a collected payment', () {
    late FakeInvoicingRepository invoicing;

    Future<void> collect(WidgetTester tester, {Object? paymentError}) async {
      await pumpPage(tester, pending: [samplePayment], invoicing: invoicing);
      repository.writeError = paymentError;
      await tester.tap(find.widgetWithText(FilledButton, 'Cobrar'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fiscal_customer_toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('fiscal_doc_number')),
        '12345',
      );
      await tester.enterText(find.byKey(const Key('fiscal_name')), 'Ana');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar'));
      await tester.pumpAndSettle();
    }

    setUp(() => invoicing = FakeInvoicingRepository()..issued = sampleInvoice);

    testWidgets('Success: an issued one needs no notice', (tester) async {
      await collect(tester);

      expect(invoicing.issueCalls, 1);
      expect(find.byKey(const Key('fiscal_notice_dialog')), findsNothing);
    });

    testWidgets('Failure: tells it and retries with the same data', (
      tester,
    ) async {
      invoicing.writeError = const NetworkFailure('timeout');
      await collect(tester);

      expect(repository.paid, [7]);
      expect(find.textContaining('El cobro está guardado'), findsOneWidget);
      expect(find.textContaining('CC 12345 · Ana'), findsOneWidget);

      invoicing.writeError = null;
      await tester.tap(find.byKey(const Key('fiscal_retry')));
      await tester.pumpAndSettle();

      expect(find.text('Documento creado: FE8'), findsOneWidget);
      expect(invoicing.lastCustomer?.documentNumber, '12345');
      expect(repository.paid, [7]);
    });

    testWidgets('Success: an earlier payment is invoiced from the list', (
      tester,
    ) async {
      invoicing.uninvoiced = [
        UninvoicedPassPayment(
          paymentId: 9,
          plate: 'ABC123',
          amount: 80000,
          paidAt: DateTime(2026, 12, 20, 15),
          invoiceRequested: true,
        ),
      ];
      await pumpPage(tester, invoicing: invoicing);
      expect(find.text('Pagos sin factura'), findsOneWidget);
      expect(
        find.text('Pagado el 20/12/2026 · Datos del cliente guardados'),
        findsOneWidget,
      );

      invoicing.uninvoiced = const [];
      await tester.tap(find.byTooltip('Emitir factura electrónica'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fiscal_issue_confirm')));
      await tester.pumpAndSettle();

      expect(find.text('Documento creado: FE8'), findsOneWidget);
      expect(find.byKey(const Key('uninvoiced_9')), findsNothing);
    });

    testWidgets('Failure: an earlier payment that fails is told', (
      tester,
    ) async {
      invoicing.uninvoiced = [
        UninvoicedPassPayment(
          paymentId: 9,
          plate: 'ABC123',
          amount: 80000,
          paidAt: DateTime(2026, 12, 20, 15),
        ),
      ];
      await pumpPage(tester, invoicing: invoicing);
      invoicing.writeError = const ValidationFailure(
        '',
        'FiscalResolutionMissingError',
      );

      await tester.tap(find.byTooltip('Emitir factura electrónica'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(invoicing.issueCalls, 0);

      await tester.tap(find.byTooltip('Emitir factura electrónica'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fiscal_issue_confirm')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('fiscal_notice_dialog')), findsOneWidget);
      expect(
        find.text('No hay resolución de numeración activa'),
        findsOneWidget,
      );
    });

    testWidgets('Security: a rejected payment is never invoiced', (
      tester,
    ) async {
      await collect(tester, paymentError: const ValidationFailure('No shift'));

      expect(repository.paid, isEmpty);
      expect(invoicing.issueCalls, 0);
      expect(find.byKey(const Key('fiscal_notice_dialog')), findsNothing);
    });
  });

  testWidgets('Success: an expiring pass can be renewed in place', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('Renovar 30 días'), findsOneWidget);
    await tester.tap(find.text('Renovar 30 días'));
    await tester.pumpAndSettle();
    expect(find.text('¿Renovar la mensualidad?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Renovar 30 días'));
    await tester.pumpAndSettle();

    final update = repository.updates.single;
    expect(update.startDate, isNotNull);
    expect(update.endDate!.difference(update.startDate!).inDays, 29);
    expect(find.text('Mensualidad renovada 30 días'), findsOneWidget);
  });

  testWidgets('Empty: no passes offers the first one', (tester) async {
    await pumpPage(tester, passes: []);

    expect(find.text('Aún no hay mensualidades'), findsOneWidget);
    expect(
      find.text(
        'Crea una mensualidad para cobrar por adelantado y agilizar la salida.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Agregar mensualidad'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('Success: an open offer shows the link-sent chip', (
    tester,
  ) async {
    await pumpPage(
      tester,
      ownerPhone: '3001112233',
      passRenewalLinks: true,
      offers: const [PassRenewalOfferSummary(monthlyPassId: 1, status: 'open')],
    );

    expect(find.text('Enlace enviado'), findsOneWidget);
  });

  testWidgets('Success: a paid offer shows the renewed-online chip', (
    tester,
  ) async {
    await pumpPage(
      tester,
      ownerPhone: '3001112233',
      passRenewalLinks: true,
      offers: const [PassRenewalOfferSummary(monthlyPassId: 1, status: 'paid')],
    );

    expect(find.text('Renovada en línea'), findsOneWidget);
  });

  testWidgets('Security: the renewal action is hidden without a phone', (
    tester,
  ) async {
    await pumpPage(tester, passRenewalLinks: true);

    expect(find.byIcon(Icons.link), findsNothing);
  });

  testWidgets('Security: the renewal action is hidden when links are off', (
    tester,
  ) async {
    await pumpPage(tester, ownerPhone: '3001112233', whatsappAuto: true);

    expect(find.byIcon(Icons.link), findsNothing);
  });

  testWidgets('Success: sending the link queues it on WhatsApp', (
    tester,
  ) async {
    await pumpPage(tester, ownerPhone: '3001112233', passRenewalLinks: true);

    await tester.tap(find.byIcon(Icons.link));
    await tester.pumpAndSettle();

    expect(repository.renewalLinks, [1]);
    expect(find.text('Enlace en cola de WhatsApp'), findsOneWidget);
  });
}
