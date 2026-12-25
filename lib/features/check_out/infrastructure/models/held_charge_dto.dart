import 'dart:convert';

import '../../../../core/sync/write_attempt.dart';
import '../../domain/entities/held_charge.dart';
import '../../domain/entities/submitted_charge.dart';

/// JSON of a held charge and the user who made it.
abstract final class HeldChargeDto {
  static String encode(HeldCharge held, String user) {
    final charge = held.charge;
    return jsonEncode({
      'user': user,
      'since': held.since.toUtc().toIso8601String(),
      'plate': held.plate,
      'session_id': charge.sessionId,
      'lot_id': charge.attempt.lotId,
      'client_ref': charge.attempt.clientRef,
      'payment_method': charge.paymentMethod,
      'card_type': charge.cardType,
      'cash_received': charge.cashReceived,
      'discount_amount': charge.discountAmount,
      'discount_reason': charge.discountReason,
      'lost_ticket': charge.lostTicket,
      'lost_ticket_reason': charge.lostTicketReason,
      'had_customer': held.hadCustomer,
    });
  }

  /// Null when [raw] cannot be read: a charge that is not exactly what was
  /// sent is useless.
  static ({String user, HeldCharge held})? decode(String raw) {
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return (
        user: json['user'] as String,
        held: HeldCharge(
          charge: _charge(json),
          plate: json['plate'] as String,
          since: DateTime.parse(json['since'] as String),
          hadCustomer: json['had_customer'] as bool,
        ),
      );
    } on Object {
      return null;
    }
  }

  static SubmittedCharge _charge(Map<String, dynamic> json) => SubmittedCharge(
    sessionId: json['session_id'] as int,
    attempt: WriteAttempt(
      clientRef: json['client_ref'] as String,
      lotId: json['lot_id'] as int,
    ),
    paymentMethod: json['payment_method'] as String,
    cardType: json['card_type'] as String?,
    cashReceived: json['cash_received'] as int?,
    discountAmount: json['discount_amount'] as int,
    discountReason: json['discount_reason'] as String?,
    lostTicket: json['lost_ticket'] as bool,
    lostTicketReason: json['lost_ticket_reason'] as String?,
  );
}
