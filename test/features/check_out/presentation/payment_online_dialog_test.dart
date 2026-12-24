import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/features/check_out/application/checkout_choice.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';
import 'package:parking_management/features/check_out/presentation/payment_method_dialog.dart';

import '../../../helpers/test_app.dart';

final _confirm = find.byKey(const Key('checkout_confirm'));
final _onlineBox = find.byKey(const Key('checkout_online_box'));

Future<CheckoutChoice? Function()> _pump(
  WidgetTester tester, {
  required CheckOutPreview preview,
}) async {
  CheckoutChoice? result;
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () async {
              result = await showCheckoutDialog(
                context,
                plate: 'ABC123',
                canDiscount: true,
                preview: preview,
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return () => result;
}

void main() {
  testWidgets('Success: paid inside the grace window hides the cash step', (
    tester,
  ) async {
    final result = await _pump(
      tester,
      preview: const CheckOutPreview(
        sessionId: 1,
        amount: 8000,
        onlinePaidAmount: 8000,
        amountDue: 0,
        graceActive: true,
      ),
    );

    expect(_onlineBox, findsOneWidget);
    expect(find.text('Pagado en línea'), findsOneWidget);
    expect(find.text('Sin cobro en caja: ya pagó en línea'), findsOneWidget);
    expect(find.byKey(const Key('checkout_cash_received')), findsNothing);
    expect(find.text('Efectivo'), findsNothing);
    expect(find.text('Confirmar salida'), findsOneWidget);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(result(), isNotNull);
    // The server owns the method: the client still sends a normal one.
    expect(result()!.method, PaymentMethod.cash);
  });

  testWidgets('Success: after the window only the difference is due', (
    tester,
  ) async {
    final result = await _pump(
      tester,
      preview: const CheckOutPreview(
        sessionId: 1,
        amount: 10000,
        onlinePaidAmount: 6000,
        amountDue: 4000,
        graceActive: false,
      ),
    );

    expect(find.text('Saldo en caja'), findsOneWidget);
    expect(
      find.text('Venció la tolerancia de salida; se cobra la diferencia'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('checkout_cash_received')), findsOneWidget);
    expect(find.text('Cobrar \$4.000'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('checkout_cash_received')),
      '3000',
    );
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    // Below the balance: the dialog stays open with the error.
    expect(result(), isNull);
    expect(find.text('El efectivo recibido no cubre el total'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('checkout_cash_received')),
      '5000',
    );
    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(result(), isNotNull);
    expect(result()!.cashReceived, 5000);
  });

  testWidgets('Success: a discount reduces only the desk balance', (
    tester,
  ) async {
    final result = await _pump(
      tester,
      preview: const CheckOutPreview(
        sessionId: 1,
        amount: 10000,
        onlinePaidAmount: 6000,
        amountDue: 4000,
        graceActive: false,
      ),
    );

    await tester.enterText(
      find.byKey(const Key('checkout_discount_amount')),
      '1000',
    );
    await tester.enterText(
      find.byKey(const Key('checkout_discount_reason')),
      'cortesia',
    );
    await tester.pump();
    expect(
      find.byKey(const Key('checkout_due_after_discount')),
      findsOneWidget,
    );
    expect(find.text('Cobrar \$3.000'), findsOneWidget);

    await tester.tap(_confirm);
    await tester.pumpAndSettle();
    expect(result(), isNotNull);
    expect(result()!.discountAmount, 1000);
  });

  group('discount against the desk balance', () {
    const paidPart = CheckOutPreview(
      sessionId: 1,
      amount: 10000,
      onlinePaidAmount: 6000,
      amountDue: 4000,
    );

    Future<void> typeDiscount(WidgetTester tester, String amount) async {
      await tester.enterText(
        find.byKey(const Key('checkout_discount_amount')),
        amount,
      );
      await tester.enterText(
        find.byKey(const Key('checkout_discount_reason')),
        'cortesia',
      );
      await tester.pump();
    }

    testWidgets('Failure: above the balance it is explained, not sent', (
      tester,
    ) async {
      final result = await _pump(tester, preview: paidPart);

      await typeDiscount(tester, '5000');

      expect(
        find.text(r'El descuento supera lo que falta cobrar en caja ($4.000)'),
        findsOneWidget,
      );
      // An invalid discount changes neither the charge nor the payment step.
      expect(find.text(r'Cobrar $4.000'), findsOneWidget);
      expect(find.byKey(const Key('checkout_cash_received')), findsOneWidget);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(result(), isNull);
    });

    testWidgets('Success: the whole balance may be discounted', (tester) async {
      final result = await _pump(tester, preview: paidPart);

      await typeDiscount(tester, '4000');
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(result()?.discountAmount, 4000);
    });

    testWidgets('Failure: inside the grace window nothing can be discounted', (
      tester,
    ) async {
      final result = await _pump(
        tester,
        preview: const CheckOutPreview(
          sessionId: 1,
          amount: 10000,
          onlinePaidAmount: 10000,
          amountDue: 0,
          graceActive: true,
        ),
      );

      await typeDiscount(tester, '1000');
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(result(), isNull);
      expect(
        find.text(r'El descuento supera lo que falta cobrar en caja ($0)'),
        findsOneWidget,
      );
    });

    testWidgets('Edge: a pass holder is not blocked, the server ignores it', (
      tester,
    ) async {
      final result = await _pump(
        tester,
        preview: const CheckOutPreview(
          sessionId: 1,
          amount: 0,
          amountDue: 0,
          hasPass: true,
        ),
      );

      await typeDiscount(tester, '1000');
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(result(), isNotNull);
    });
  });

  group('lost ticket on a stay paid online', () {
    Future<void> loseTicket(WidgetTester tester) async {
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Motivo (ticket perdido)'),
        'no aparece',
      );
      await tester.pump();
    }

    testWidgets('Success: collects the fee less the online payment', (
      tester,
    ) async {
      final result = await _pump(
        tester,
        preview: const CheckOutPreview(
          sessionId: 1,
          amount: 10000,
          onlinePaidAmount: 6000,
          amountDue: 4000,
          lostTicketAmount: 20000,
          lostTicketDue: 14000,
        ),
      );

      await loseTicket(tester);

      expect(find.byKey(const Key('checkout_lost_ticket_fee')), findsOneWidget);
      expect(find.text(r'$20.000'), findsWidgets);
      expect(find.text(r'Cobrar $14.000'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('checkout_cash_received')),
        '15000',
      );
      await tester.pump();
      expect(find.text('Cambio'), findsOneWidget);
      expect(find.text(r'$1.000'), findsOneWidget);

      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(result()?.cashReceived, 15000);
      expect(result()?.lostTicket, isTrue);
    });

    testWidgets('Success: nothing to collect inside the grace window', (
      tester,
    ) async {
      final result = await _pump(
        tester,
        preview: const CheckOutPreview(
          sessionId: 1,
          amount: 10000,
          onlinePaidAmount: 10000,
          amountDue: 0,
          graceActive: true,
          lostTicketAmount: 20000,
          lostTicketDue: 0,
        ),
      );

      await loseTicket(tester);

      expect(find.text('Confirmar salida'), findsOneWidget);
      expect(find.byKey(const Key('checkout_cash_received')), findsNothing);
      await tester.tap(_confirm);
      await tester.pumpAndSettle();
      expect(result()?.lostTicket, isTrue);
      expect(result()?.cashReceived, isNull);
    });

    testWidgets('Failure: the discount is checked against the lost fee', (
      tester,
    ) async {
      final result = await _pump(
        tester,
        preview: const CheckOutPreview(
          sessionId: 1,
          amount: 10000,
          onlinePaidAmount: 6000,
          amountDue: 4000,
          lostTicketAmount: 20000,
          lostTicketDue: 14000,
        ),
      );

      await loseTicket(tester);
      await tester.enterText(
        find.byKey(const Key('checkout_discount_amount')),
        '14001',
      );
      await tester.enterText(
        find.byKey(const Key('checkout_discount_reason')),
        'cortesia',
      );
      await tester.tap(_confirm);
      await tester.pumpAndSettle();

      expect(result(), isNull);
      expect(
        find.text(r'El descuento supera lo que falta cobrar en caja ($14.000)'),
        findsOneWidget,
      );
    });
  });
}
