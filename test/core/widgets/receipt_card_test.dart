import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/qr_code.dart';
import 'package:parking_management/core/fare/fare_adjustment.dart';
import 'package:parking_management/core/utils/formatters.dart';
import 'package:parking_management/core/widgets/receipt_card.dart';

import '../../helpers/test_app.dart';

ReceiptData _checkOutData() => ReceiptData(
  kind: ReceiptKind.checkOut,
  plate: 'ABC123',
  entryTime: DateTime(2026, 1, 1, 8, 30),
  exitTime: DateTime(2026, 1, 1, 11, 45),
  amountCharged: 12500,
  ticketNumber: 'TCK-000042',
);

ReceiptData _checkInData({String? evidenceUrl}) => ReceiptData(
  kind: ReceiptKind.checkIn,
  plate: 'ABC123',
  entryTime: DateTime(2026, 1, 1, 8, 30),
  photoCount: 1,
  evidenceUrl: evidenceUrl,
);

ReceiptData _cardData() => ReceiptData(
  kind: ReceiptKind.checkOut,
  plate: 'ABC123',
  entryTime: DateTime(2026, 1, 1, 8, 30),
  exitTime: DateTime(2026, 1, 1, 11, 45),
  amountCharged: 12500,
  paymentMethod: 'card',
  cardType: 'debit',
  ticketNumber: 'TCK-000042',
);

ReceiptData _cashData() => ReceiptData(
  kind: ReceiptKind.checkOut,
  plate: 'ABC123',
  entryTime: DateTime(2026, 1, 1, 8, 30),
  exitTime: DateTime(2026, 1, 1, 11, 45),
  amountCharged: 12500,
  paymentMethod: 'cash',
  cashReceived: 20000,
  cashChange: 7500,
  ticketNumber: 'TCK-000042',
);

void main() {
  testWidgets('check-out receipt formats date, duration and amount', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(
            child: ReceiptCard(data: _checkOutData()),
          ),
        ),
      ),
    );

    expect(find.text('01/01/2026 08:30:00'), findsOneWidget);
    expect(find.text('01/01/2026 11:45:00'), findsOneWidget);
    expect(find.text('3 h 15 min'), findsOneWidget);
    expect(find.text(r'$12.500'), findsOneWidget);
    expect(find.text('TCK-000042'), findsOneWidget);
  });

  testWidgets('check-out summary offers Generar recibo and Cerrar', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(Material(child: ReceiptSummaryDialog(data: _checkOutData()))),
    );

    expect(find.text('Generar recibo'), findsOneWidget);
    expect(find.text('Cerrar'), findsOneWidget);
  });

  testWidgets('Generar recibo opens the full receipt', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showReceiptSummary(context, _checkOutData()),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generar recibo'));
    await tester.pumpAndSettle();

    expect(find.text('SALIDA REGISTRADA'), findsOneWidget);
    expect(find.text('TCK-000042'), findsOneWidget);
    expect(find.text('Cerrar'), findsOneWidget);
  });

  testWidgets('check-in receipt shows photos and no amount', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(
            child: ReceiptCard(
              data: ReceiptData(
                kind: ReceiptKind.checkIn,
                plate: 'XYZ999',
                entryTime: DateTime(2026, 1, 1, 9, 0),
                photoCount: 2,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('Entrada registrada'), findsNothing);
    expect(find.text('Fotos de evidencia'), findsOneWidget);
    expect(find.text('2 fotos'), findsOneWidget);
    expect(find.text('Salida registrada'), findsNothing);
  });

  testWidgets('the summary can offer a next action that closes it', (
    tester,
  ) async {
    var started = 0;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showReceiptSummary(
                context,
                _checkOutData(),
                nextActionLabel: 'Nuevo cobro',
                onNextAction: () => started++,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo cobro'));
    await tester.pumpAndSettle();

    expect(started, 1);
    expect(find.text('Nuevo cobro'), findsNothing);
  });

  testWidgets('check-in receipt embeds the exit QR', (tester) async {
    await tester.pumpWidget(
      testApp(
        Material(
          child: SingleChildScrollView(
            child: ReceiptCard(
              data: ReceiptData(
                kind: ReceiptKind.checkIn,
                plate: 'ABC123',
                entryTime: DateTime(2026, 1, 1, 8, 30),
                photoCount: 1,
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(QrCode), findsOneWidget);
    expect(
      find.text('Presenta este código al salir para registrar la salida'),
      findsOneWidget,
    );
  });

  testWidgets('check-out receipt has no exit QR', (tester) async {
    await tester.pumpWidget(
      testApp(
        Material(
          child: SingleChildScrollView(
            child: ReceiptCard(data: _checkOutData()),
          ),
        ),
      ),
    );

    expect(find.byType(QrCode), findsNothing);
  });

  testWidgets('the check-out QR is bigger and the evidence QR sits below', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(
            child: ReceiptCard(
              data: _checkInData(
                evidenceUrl:
                    'https://app.test/evidence?session=43&plate=ABC123',
              ),
            ),
          ),
        ),
      ),
    );

    final codes = tester.widgetList<QrCode>(find.byType(QrCode)).toList();
    expect(codes, hasLength(2));
    expect(codes[0].data, 'ABC123');
    expect(codes[0].size, 176);
    expect(codes[1].data, contains('/evidence?session=43'));
    expect(codes[1].size, 88);
    expect(
      find.text('Evidencias del vehículo: escanea (clave: placa)'),
      findsOneWidget,
    );
  });

  testWidgets('no evidence QR when the app URL is not configured', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(child: ReceiptCard(data: _checkInData())),
        ),
      ),
    );

    expect(find.byType(QrCode), findsOneWidget);
  });

  testWidgets('a card receipt names debit or credit', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(child: ReceiptCard(data: _cardData())),
        ),
      ),
    );

    expect(find.text('Tarjeta · Débito'), findsOneWidget);
  });

  testWidgets('a cash receipt shows the amount received and change', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(child: ReceiptCard(data: _cashData())),
        ),
      ),
    );

    expect(find.text('Recibido'), findsOneWidget);
    expect(find.text(r'$20.000'), findsOneWidget);
    expect(find.text('Cambio'), findsOneWidget);
    expect(find.text(r'$7.500'), findsOneWidget);
  });

  testWidgets('an online payment shows what the customer already paid', (
    tester,
  ) async {
    final data = ReceiptData(
      kind: ReceiptKind.checkOut,
      plate: 'ABC123',
      entryTime: DateTime(2026, 1, 1, 8, 30),
      exitTime: DateTime(2026, 1, 1, 11, 45),
      amountCharged: 12500,
      paymentMethod: 'online',
      onlinePaidAmount: 12500,
      ticketNumber: 'TCK-000042',
    );
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(child: ReceiptCard(data: data)),
        ),
      ),
    );

    expect(find.text('Pagado en línea'), findsOneWidget);
    expect(find.text(r'$12.500'), findsWidgets);
    // The payment method label comes from the l10n, not the wire value.
    expect(find.text('En línea'), findsOneWidget);
    expect(find.text('online'), findsNothing);
  });

  testWidgets('an agreement line is printed under the fare', (tester) async {
    final data = ReceiptData(
      kind: ReceiptKind.checkOut,
      plate: 'ABC123',
      entryTime: DateTime(2026, 1, 1, 8, 30),
      exitTime: DateTime(2026, 1, 1, 11, 45),
      amountCharged: 4500,
      grossAmount: 9000,
      adjustments: const [
        FareAdjustment(
          type: FareAdjustmentType.merchant,
          refId: 4,
          label: 'Cafe Uno',
          kind: 'percentage',
          amount: 4500,
        ),
      ],
      paymentMethod: 'cash',
      ticketNumber: 'TCK-000042',
    );
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(child: ReceiptCard(data: data)),
        ),
      ),
    );

    expect(find.text('Tarifa'), findsOneWidget);
    expect(find.text('Convenio Cafe Uno'), findsOneWidget);
    expect(find.text('-${Formatters.money(4500)}'), findsOneWidget);
  });

  testWidgets('Imprimir closes the receipt before the print sheet', (
    tester,
  ) async {
    var printed = false;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showReceipt(
                context,
                _checkOutData(),
                onPrint: () async => printed = true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(ReceiptCard), findsOneWidget);

    await tester.tap(find.text('Imprimir'));
    await tester.pumpAndSettle();

    expect(printed, isTrue);
    expect(find.byType(ReceiptCard), findsNothing);
  });

  group('summary with a printer', () {
    Future<void> openSummary(
      WidgetTester tester, {
      required Future<void> Function() onPrint,
      VoidCallback? onNext,
    }) async {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showReceiptSummary(
                  context,
                  _checkOutData(),
                  onPrint: onPrint,
                  nextActionLabel: onNext == null ? null : 'Nuevo cobro',
                  onNextAction: onNext,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('Success: Imprimir is primary and closes the summary first', (
      tester,
    ) async {
      var printed = 0;
      await openSummary(tester, onPrint: () async => printed++, onNext: () {});

      expect(find.widgetWithText(FilledButton, 'Imprimir'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'Ver recibo'), findsOneWidget);
      expect(find.text('Generar recibo'), findsNothing);
      expect(find.text('Nuevo cobro'), findsOneWidget);

      await tester.tap(find.text('Imprimir'));
      await tester.pumpAndSettle();

      expect(printed, 1);
      expect(find.byType(ReceiptSummaryDialog), findsNothing);
    });

    testWidgets('Success: Ver recibo opens the full receipt', (tester) async {
      await openSummary(tester, onPrint: () async {});

      await tester.tap(find.text('Ver recibo'));
      await tester.pumpAndSettle();

      expect(find.text('SALIDA REGISTRADA'), findsOneWidget);
    });

    testWidgets('A11y: the summary actions meet the tap target guideline', (
      tester,
    ) async {
      await openSummary(tester, onPrint: () async {}, onNext: () {});

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    });
  });

  group('loyalty', () {
    testWidgets('entry receipt prints visit n of N when known', (tester) async {
      final data = ReceiptData(
        kind: ReceiptKind.checkIn,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        loyaltyVisits: 3,
        loyaltyRequired: 5,
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(child: ReceiptCard(data: data)),
          ),
        ),
      );

      expect(find.text('Visita 4 de 5'), findsOneWidget);
    });

    testWidgets('exit receipt prints reward earned', (tester) async {
      final data = ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        exitTime: DateTime(2026, 1, 1, 10, 30),
        amountCharged: 6000,
        loyaltyVisits: 0,
        loyaltyRequired: 5,
        loyaltyRewardEarned: true,
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(child: ReceiptCard(data: data)),
          ),
        ),
      );

      expect(find.text('¡Recompensa ganada!'), findsOneWidget);
      expect(find.text('Visita 1 de 5'), findsNothing);
    });

    testWidgets('no loyalty line without data', (tester) async {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: ReceiptCard(data: _checkOutData()),
            ),
          ),
        ),
      );

      expect(find.textContaining('Visita'), findsNothing);
      expect(find.text('¡Recompensa ganada!'), findsNothing);
    });

    testWidgets('Security: a pending sync receipt prints no loyalty line', (
      tester,
    ) async {
      final data = ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        exitTime: DateTime(2026, 1, 1, 10, 30),
        amountCharged: 6000,
        loyaltyVisits: 3,
        loyaltyRequired: 5,
        pendingSync: true,
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(child: ReceiptCard(data: data)),
          ),
        ),
      );

      expect(find.textContaining('Visita'), findsNothing);
      expect(find.textContaining('sin conexión'), findsOneWidget);
    });

    testWidgets('Success: a queued entry does not announce an exit', (
      tester,
    ) async {
      final data = ReceiptData(
        kind: ReceiptKind.checkIn,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        pendingSync: true,
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(child: ReceiptCard(data: data)),
          ),
        ),
      );

      expect(
        find.text('Entrada guardada sin conexión: ABC123'),
        findsOneWidget,
      );
      expect(find.textContaining('Salida guardada'), findsNothing);
    });

    testWidgets('a reward adjustment uses its own label', (tester) async {
      final data = ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        exitTime: DateTime(2026, 1, 1, 10, 30),
        amountCharged: 0,
        grossAmount: 6000,
        adjustments: const [
          FareAdjustment(
            type: FareAdjustmentType.reward,
            refId: 7,
            label: 'loyalty',
            kind: 'free_stay',
            amount: 6000,
          ),
        ],
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(child: ReceiptCard(data: data)),
          ),
        ),
      );

      expect(find.text('Recompensa de fidelidad'), findsOneWidget);
    });
  });

  group('fiscal', () {
    testWidgets('shows the number, CUFE and QR', (tester) async {
      final data = ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        exitTime: DateTime(2026, 1, 1, 10, 30),
        amountCharged: 11900,
        fiscalNumber: 'SETP7',
        fiscalType: 'pos',
        cufe: 'CUFE-7',
        fiscalQr: 'https://qr.test/7',
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(child: ReceiptCard(data: data)),
          ),
        ),
      );

      expect(find.text('SETP7'), findsOneWidget);
      expect(find.textContaining('CUFE-7'), findsOneWidget);
      expect(find.text('DOCUMENTO EQUIVALENTE POS'), findsOneWidget);
      expect(find.byType(QrCode), findsWidgets);
    });

    testWidgets('shows the pending label while the provider processes', (
      tester,
    ) async {
      final data = ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        exitTime: DateTime(2026, 1, 1, 10, 30),
        amountCharged: 11900,
        fiscalNumber: 'SETP7',
        fiscalPending: true,
      );
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(child: ReceiptCard(data: data)),
          ),
        ),
      );

      expect(find.text('Documento electrónico en proceso'), findsOneWidget);
    });

    testWidgets('no fiscal block without a document', (tester) async {
      await tester.pumpWidget(
        testApp(
          Scaffold(
            body: SingleChildScrollView(
              child: ReceiptCard(data: _checkOutData()),
            ),
          ),
        ),
      );

      expect(find.text('DOCUMENTO EQUIVALENTE POS'), findsNothing);
      expect(find.textContaining('CUFE'), findsNothing);
    });
  });

  group('a monthly pass payment', () {
    Future<void> pump(WidgetTester tester, {bool voided = false}) =>
        tester.pumpWidget(
          testApp(
            Scaffold(
              body: SingleChildScrollView(
                child: ReceiptCard(
                  data: ReceiptData.passPayment(
                    plate: 'ABC123',
                    paidAt: DateTime.utc(2026, 1, 2, 22, 30),
                    amount: 100000,
                    method: 'cash',
                    pass: PassReceiptDetails(
                      paymentNumber: 7,
                      period: (
                        start: DateTime(2026, 1, 1),
                        end: DateTime(2026, 1, 31),
                      ),
                      registeredBy: 'Luis',
                      voided: voided,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

    testWidgets('Success: shows the period, the number and the amount', (
      tester,
    ) async {
      await pump(tester);

      expect(find.text('RECIBO DE MENSUALIDAD'), findsOneWidget);
      expect(find.text('01/01/2026 - 31/01/2026'), findsOneWidget);
      expect(find.text('02/01/2026 22:30:00'), findsOneWidget);
      expect(find.text('Efectivo'), findsOneWidget);
      expect(find.text('Luis'), findsOneWidget);
      expect(find.text(r'$100.000'), findsOneWidget);
      expect(find.byKey(const Key('pass_receipt_voided')), findsNothing);
    });

    testWidgets('Failure: a voided payment says it', (tester) async {
      await pump(tester, voided: true);

      expect(
        find.text('PAGO ANULADO: este recibo no prueba un pago'),
        findsOneWidget,
      );
    });

    testWidgets('Security: it carries no entry code', (tester) async {
      await pump(tester);

      expect(find.byType(QrCode), findsNothing);
      expect(find.text('Entrada'), findsNothing);
    });
  });
}
