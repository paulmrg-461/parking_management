import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/lot/lot_param.dart';
import '../../../core/network/supabase_error_mapper.dart';
import '../../../core/pagination/paged_result.dart';
import '../domain/entities/capacity_snapshot.dart';
import '../domain/entities/check_out_preview.dart';
import '../domain/entities/check_out_receipt.dart';
import '../domain/entities/dashboard_trend.dart';
import '../domain/entities/lot_setup_status.dart';
import '../domain/entities/occupancy_forecast.dart';
import '../domain/entities/occupancy_snapshot.dart';
import '../domain/entities/slot_board.dart';
import '../domain/entities/open_session.dart';
import '../domain/entities/today_summary.dart';
import 'models/check_out_receipt_dto.dart';
import 'models/open_session_dto.dart';

abstract class CheckOutRemoteDataSource {
  Future<PagedResult<OpenSession>> listOpenSessions({
    required int limit,
    required int offset,
    String? plate,
  });

  Future<CheckOutReceipt> checkOut(
    int sessionId, {
    DateTime? clientExitTime,
    String? idempotencyKey,
    String paymentMethod = 'cash',
    int discountAmount = 0,
    String? discountReason,
    bool lostTicket = false,
    String? lostTicketReason,
    String? cardType,
    int? cashReceived,
    int? lotId,
  });

  Future<OccupancySnapshot> occupancy();

  Future<CapacitySnapshot> capacitySnapshot();

  Future<SlotBoard> slotBoard();

  Future<TodaySummary> todaySummary();

  Future<DashboardTrend> dashboardTrend({int days = 7});

  Future<LotSetupStatus> lotSetup();

  Future<OccupancyForecast> occupancyForecast({int horizon = 12});

  Future<CheckOutPreview> preview(int sessionId);
}

class SupabaseCheckOutRemoteDataSource implements CheckOutRemoteDataSource {
  SupabaseCheckOutRemoteDataSource(this._client);

  final SupabaseClient _client;

  static const _view = 'open_sessions_view';

  @override
  Future<PagedResult<OpenSession>> listOpenSessions({
    required int limit,
    required int offset,
    String? plate,
  }) async {
    try {
      var query = _client
          .from(_view)
          .select(
            'id, vehicle_id, plate, entry_time, has_pass, photo_count, '
            'left_keys, online_paid_amount, online_grace_until',
          );
      if (plate != null && plate.trim().isNotEmpty) {
        query = query.ilike('plate', '%${plate.trim()}%');
      }
      final response = await query
          .order('entry_time')
          .range(offset, offset + limit - 1)
          .count(CountOption.exact);
      final items = [
        for (final row in response.data)
          OpenSessionDto.fromJson(row).toDomain(),
      ];
      return PagedResult(items, total: response.count);
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<CapacitySnapshot> capacitySnapshot() async {
    try {
      final result = await _client.rpc('capacity_snapshot');
      return CapacitySnapshot.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<SlotBoard> slotBoard() async {
    try {
      final result = await _client.rpc('slot_board');
      return SlotBoard.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<OccupancySnapshot> occupancy() async {
    try {
      final result = await _client.rpc('occupancy_snapshot');
      return OccupancySnapshot.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<CheckOutPreview> preview(int sessionId) async {
    try {
      final result = await _client.rpc(
        'check_out_preview',
        params: {'p_session_id': sessionId},
      );
      return CheckOutPreview.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<TodaySummary> todaySummary() async {
    try {
      final result = await _client.rpc('dashboard_today');
      return TodaySummary.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<DashboardTrend> dashboardTrend({int days = 7}) async {
    try {
      final result = await _client.rpc(
        'dashboard_trend',
        params: {'p_days': days},
      );
      return DashboardTrend.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<OccupancyForecast> occupancyForecast({int horizon = 12}) async {
    try {
      final result = await _client.rpc(
        'occupancy_forecast',
        params: {'p_horizon_hours': horizon},
      );
      if (result is! Map) {
        return OccupancyForecast.unavailable;
      }
      return OccupancyForecast.fromJson(Map<String, dynamic>.from(result));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<LotSetupStatus> lotSetup() async {
    try {
      final result = await _client.rpc('lot_setup_status');
      return LotSetupStatus.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<CheckOutReceipt> checkOut(
    int sessionId, {
    DateTime? clientExitTime,
    String? idempotencyKey,
    String paymentMethod = 'cash',
    int discountAmount = 0,
    String? discountReason,
    bool lostTicket = false,
    String? lostTicketReason,
    String? cardType,
    int? cashReceived,
    int? lotId,
  }) async {
    try {
      final result = await _client.rpc(
        'check_out',
        params: {
          'p_session_id': sessionId,
          'p_payment_method': paymentMethod,
          'p_card_type': ?cardType,
          'p_cash_received': ?cashReceived,
          if (discountAmount > 0) 'p_discount_amount': discountAmount,
          'p_discount_reason': ?discountReason,
          if (lostTicket) ...{
            'p_lost_ticket': true,
            'p_lost_ticket_reason': ?lostTicketReason,
          },
          if (clientExitTime != null)
            'p_client_exit_time': clientExitTime.toUtc().toIso8601String(),
          'p_idempotency_key': ?idempotencyKey,
          'p_lot_id': ?lotParamFor(_client, lotId),
        },
      );
      return CheckOutReceiptDto.fromJson(
        Map<String, dynamic>.from(result as Map),
      ).toDomain();
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }
}
