import 'package:equatable/equatable.dart';

import '../../../../core/sync/write_attempt.dart';

/// A charge exactly as it was sent: the server only answers its key with the
/// stored receipt when the payload is the same (migration 0176).
class SubmittedCharge extends Equatable {
  const SubmittedCharge({
    required this.sessionId,
    required this.attempt,
    required this.paymentMethod,
    this.cardType,
    this.cashReceived,
    this.discountAmount = 0,
    this.discountReason,
    this.lostTicket = false,
    this.lostTicketReason,
  });

  final int sessionId;
  final WriteAttempt attempt;
  final String paymentMethod;
  final String? cardType;
  final int? cashReceived;
  final int discountAmount;
  final String? discountReason;
  final bool lostTicket;
  final String? lostTicketReason;

  @override
  List<Object?> get props => [
    sessionId,
    attempt,
    paymentMethod,
    cardType,
    cashReceived,
    discountAmount,
    discountReason,
    lostTicket,
    lostTicketReason,
  ];
}
