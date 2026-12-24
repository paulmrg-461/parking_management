import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/features/check_out/application/check_out_attempt.dart';
import 'package:parking_management/features/check_out/application/checkout_choice.dart';

String _id(CheckoutChoice choice, {int sessionId = 1, int? lotId = 1}) =>
    checkOutAttemptOf((sessionId: sessionId, lotId: lotId), choice);

void main() {
  const cash = CheckoutChoice(method: PaymentMethod.cash);

  test('Success: what the server ignores does not change the attempt', () {
    expect(
      _id(
        const CheckoutChoice(
          method: PaymentMethod.cash,
          cardType: CardType.debit,
          cashReceived: 0,
          discountReason: 'unused',
          lostTicketReason: 'unused',
        ),
      ),
      _id(cash),
    );
  });

  test('Failure: every hashed field makes another attempt', () {
    const choices = [
      cash,
      CheckoutChoice(method: PaymentMethod.transfer),
      CheckoutChoice(method: PaymentMethod.card, cardType: CardType.debit),
      CheckoutChoice(method: PaymentMethod.card, cardType: CardType.credit),
      CheckoutChoice(method: PaymentMethod.cash, cashReceived: 10000),
      CheckoutChoice(
        method: PaymentMethod.cash,
        discountAmount: 500,
        discountReason: 'a',
      ),
      CheckoutChoice(
        method: PaymentMethod.cash,
        discountAmount: 500,
        discountReason: 'b',
      ),
      CheckoutChoice(
        method: PaymentMethod.cash,
        discountAmount: 600,
        discountReason: 'a',
      ),
      CheckoutChoice(
        method: PaymentMethod.cash,
        lostTicket: true,
        lostTicketReason: 'a',
      ),
      CheckoutChoice(
        method: PaymentMethod.cash,
        lostTicket: true,
        lostTicketReason: 'b',
      ),
    ];

    expect({for (final choice in choices) _id(choice)}, hasLength(10));
  });

  test('Security: neither a session nor a lot shares its attempt', () {
    expect(_id(cash, sessionId: 2), isNot(_id(cash)));
    expect(_id(cash, lotId: 2), isNot(_id(cash)));
  });
}
