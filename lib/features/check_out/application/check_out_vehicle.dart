import '../../../core/error/failure.dart';
import '../../../core/sync/write_attempt.dart';
import '../domain/entities/check_out_receipt.dart';
import '../domain/repositories/check_out_repository.dart';

/// Use case: closes a parking session. Sessions still waiting to sync
/// (client-side negative ids) have no server id yet and are rejected here,
/// so they can never be sent or queued as a check-out.
class CheckOutVehicle {
  CheckOutVehicle(this._repository);

  final CheckOutRepository _repository;

  Future<CheckOutReceipt> call(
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
    if (sessionId <= 0) {
      throw const ValidationFailure(
        'This check-in is still waiting to sync; try again once online',
        ClientFailureCodes.pendingSyncCheckOut,
      );
    }
    return _repository.checkOut(
      sessionId,
      attempt: attempt,
      paymentMethod: paymentMethod,
      discountAmount: discountAmount,
      discountReason: discountReason,
      lostTicket: lostTicket,
      lostTicketReason: lostTicketReason,
      cardType: cardType,
      cashReceived: cashReceived,
      plate: plate,
      entryTime: entryTime,
    );
  }
}
