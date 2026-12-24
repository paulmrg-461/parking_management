import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/pagination/paged_result.dart';
import '../../../core/sync/pending_mutation.dart';
import '../../../core/sync/queued_attempt.dart';
import '../../../core/sync/sync_outbox.dart';
import '../../../core/sync/write_attempt.dart';
import '../domain/entities/capacity_snapshot.dart';
import '../domain/entities/check_out_preview.dart';
import '../domain/entities/check_out_receipt.dart';
import '../domain/entities/dashboard_trend.dart';
import '../domain/entities/lot_setup_status.dart';
import '../domain/entities/occupancy_forecast.dart';
import '../domain/entities/occupancy_snapshot.dart';
import '../domain/entities/slot_board.dart';
import '../domain/entities/open_session.dart';
import '../domain/entities/submitted_charge.dart';
import '../domain/entities/today_summary.dart';
import '../domain/repositories/check_out_repository.dart';
import 'check_out_remote_data_source.dart';

/// Check-out tries remote first, same as before. On `NetworkFailure` it now
/// queues a `checkOut`/`close` mutation instead of rethrowing, carrying the
/// attempt time as `client_exit_time` so the fare is computed against when
/// the operator actually acted, not whenever the device reconnects (see
/// `design.md`). The immediate result is a pending receipt with no amount.
class CheckOutRepositoryImpl implements CheckOutRepository {
  CheckOutRepositoryImpl(this._remote, this._outbox);

  final CheckOutRemoteDataSource _remote;
  final SyncOutbox _outbox;

  @override
  Future<PagedResult<OpenSession>> listOpenSessions({
    int offset = 0,
    int limit = defaultPageSize,
    String? plate,
  }) => _remote.listOpenSessions(limit: limit, offset: offset, plate: plate);

  @override
  Future<OccupancySnapshot> occupancy() => _remote.occupancy();

  @override
  Future<CapacitySnapshot> capacitySnapshot() => _remote.capacitySnapshot();

  @override
  Future<SlotBoard> slotBoard() => _remote.slotBoard();

  @override
  Future<TodaySummary> todaySummary() => _remote.todaySummary();

  @override
  Future<DashboardTrend> dashboardTrend({int days = 7}) =>
      _remote.dashboardTrend(days: days);

  @override
  Future<LotSetupStatus> lotSetup() => _remote.lotSetup();

  @override
  Future<OccupancyForecast> occupancyForecast({int horizon = 12}) =>
      _remote.occupancyForecast(horizon: horizon);

  @override
  Future<CheckOutPreview> preview(int sessionId) => _remote.preview(sessionId);

  @override
  Future<CheckOutReceipt> checkOut(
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
    final exitTime = DateTime.now().toUtc();
    final business = <String, Object?>{
      'lot_id': attempt.lotId,
      'payment_method': paymentMethod,
      'discount_amount': discountAmount,
      'discount_reason': discountReason,
      'card_type': cardType,
      'cash_received': cashReceived,
      'lost_ticket': lostTicket ? true : null,
      'lost_ticket_reason': lostTicket ? lostTicketReason : null,
    };
    // Already queued (maybe from a page that is gone): the entry owns the key.
    final queuedRef = await _outbox.queuedRefOf(
      QueuedAttemptQuery(
        entity: MutationEntity.checkOut,
        entityId: sessionId,
        business: business,
      ),
    );
    // Same key for the online attempt and any queued replay: a response lost
    // after the server committed must not become a dead letter on retry.
    final clientRef = queuedRef ?? attempt.clientRef;
    try {
      return await _remote.checkOut(
        sessionId,
        idempotencyKey: clientRef,
        paymentMethod: paymentMethod,
        discountAmount: discountAmount,
        discountReason: discountReason,
        lostTicket: lostTicket,
        lostTicketReason: lostTicketReason,
        cardType: cardType,
        cashReceived: cashReceived,
        lotId: attempt.lotId,
      );
    } on NetworkFailure {
      if (queuedRef == null) {
        await _enqueue(
          sessionId,
          exitTime: exitTime,
          payload: {...business, 'client_ref': clientRef},
        );
      }
    }
    // The amount stays unknown (billing is backend-only), but the plate and
    // entry time come from the open session so the summary/print is not
    // blank; legacy callers without them fall back to placeholders.
    return CheckOutReceipt(
      id: sessionId,
      plate: plate ?? '',
      entryTime: entryTime ?? exitTime,
      exitTime: exitTime,
      amountCharged: null,
      ticketNumber: null,
      paymentMethod: paymentMethod,
      cardType: cardType,
      cashReceived: cashReceived,
      discountAmount: discountAmount,
      discountReason: discountReason,
      lostTicket: lostTicket,
      pendingSync: true,
    );
  }

  @override
  Future<CheckOutReceipt> storedReceipt(SubmittedCharge charge) =>
      _remote.checkOut(
        charge.sessionId,
        idempotencyKey: charge.attempt.clientRef,
        paymentMethod: charge.paymentMethod,
        discountAmount: charge.discountAmount,
        discountReason: charge.discountReason,
        lostTicket: charge.lostTicket,
        lostTicketReason: charge.lostTicketReason,
        cardType: charge.cardType,
        cashReceived: charge.cashReceived,
        lotId: charge.attempt.lotId,
      );

  /// Queues the attempt time captured BEFORE the first request (never at
  /// replay) plus the `client_ref` used by that attempt, which becomes the
  /// `Idempotency-Key` of every replay. Absent fields are left out.
  Future<void> _enqueue(
    int sessionId, {
    required DateTime exitTime,
    required Map<String, Object?> payload,
  }) => _outbox.enqueue(
    PendingMutation(
      entityType: MutationEntity.checkOut,
      operation: MutationOperation.close,
      entityId: sessionId,
      payloadJson: jsonEncode({
        'client_exit_time': exitTime.toIso8601String(),
        for (final MapEntry(:key, :value) in payload.entries) key: ?value,
      }),
      enqueuedAt: exitTime,
    ),
  );
}
