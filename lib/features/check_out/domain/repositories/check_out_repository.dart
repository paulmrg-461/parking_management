import '../../../../core/pagination/paged_result.dart';
import '../../../../core/sync/write_attempt.dart';
import '../entities/capacity_snapshot.dart';
import '../entities/check_out_preview.dart';
import '../entities/check_out_receipt.dart';
import '../entities/dashboard_trend.dart';
import '../entities/lot_setup_status.dart';
import '../entities/occupancy_forecast.dart';
import '../entities/occupancy_snapshot.dart';
import '../entities/slot_board.dart';
import '../entities/open_session.dart';
import '../entities/submitted_charge.dart';
import '../entities/today_summary.dart';

abstract class CheckOutRepository {
  /// One page of open sessions (`limit`/`offset`, `X-Total-Count`).
  Future<PagedResult<OpenSession>> listOpenSessions({
    int offset = 0,
    int limit = defaultPageSize,
    String? plate,
  });

  /// Closes [sessionId] using the backend clock. Offline, the attempt time
  /// is queued as `client_exit_time` and replayed by
  /// `CheckOutMutationReplayer`. [plate] and [entryTime] (from the open
  /// session) only fill the pending receipt returned while offline.
  ///
  /// [attempt] belongs to the caller: a retry of the same charge must pass the
  /// same one, so a charge whose answer was lost returns its first receipt.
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
  });

  /// Fare the customer would pay right now (no side effects).
  Future<CheckOutPreview> preview(int sessionId);

  /// Space configuration and what is inside (home dashboard).
  Future<CapacitySnapshot> capacitySnapshot();

  /// Visual board: capacities, cars inside and active holds.
  Future<SlotBoard> slotBoard();

  /// Open sessions + capacity per category (any signed-in user).
  Future<OccupancySnapshot> occupancy();

  /// Today's revenue/entries/exits for the active site (home dashboard).
  Future<TodaySummary> todaySummary();

  /// Daily revenue/entries/exits for the last [days] business days.
  Future<DashboardTrend> dashboardTrend({int days = 7});

  /// First-steps checklist of the active site (home onboarding card).
  Future<LotSetupStatus> lotSetup();

  /// "Will it be full at 6 pm?" for the next [horizon] hours.
  Future<OccupancyForecast> occupancyForecast({int horizon = 12});

  /// Sends [charge] again as it was. Only for a session the server already
  /// reported closed: it answers with the receipt stored for that key or
  /// refuses it, so nothing is charged, and it is never queued.
  Future<CheckOutReceipt> storedReceipt(SubmittedCharge charge);
}
