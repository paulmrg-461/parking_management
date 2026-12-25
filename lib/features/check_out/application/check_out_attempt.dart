import 'dart:convert';

import '../../../core/receipt/payment_method.dart';
import 'checkout_choice.dart';

/// Identity of a charge: the fields `check_out` hashes (migration 0176),
/// normalized the same way, plus the lot. Equal identities may share an
/// idempotency key; any other choice needs a new one.
String checkOutAttemptOf(
  ({int sessionId, int? lotId}) target,
  CheckoutChoice choice,
) {
  final discount = choice.discountAmount > 0 ? choice.discountAmount : 0;
  final cash = choice.method == PaymentMethod.cash ? choice.cashReceived : null;
  return jsonEncode([
    target.lotId,
    target.sessionId,
    choice.method.wire,
    if (choice.method == PaymentMethod.card) choice.cardType?.wire else null,
    cash == 0 ? null : cash,
    discount,
    discount > 0 ? _text(choice.discountReason) : null,
    choice.lostTicket,
    choice.lostTicket ? _text(choice.lostTicketReason) : null,
  ]);
}

String? _text(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}
