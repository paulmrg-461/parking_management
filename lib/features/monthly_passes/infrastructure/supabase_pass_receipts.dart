import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/error/failure.dart';
import '../../../core/network/supabase_error_mapper.dart';
import '../domain/entities/pass_receipt.dart';
import '../domain/repositories/pass_receipts.dart';

/// `pass_payment_receipt` (migration 0200).
class SupabasePassReceipts implements PassReceipts {
  SupabasePassReceipts(this._client);

  final SupabaseClient _client;

  @override
  Future<PassReceipt?> find(int monthlyPassId) async {
    try {
      final row = await _client.rpc(
        'pass_payment_receipt',
        params: {'p_monthly_pass_id': monthlyPassId},
      );
      return row == null ? null : _receipt(Map.from(row as Map));
    } on PostgrestException catch (error) {
      throw error.code == 'PGRST202'
          ? const ValidationFailure('', PassReceipts.unavailableCode)
          : mapSupabaseError(error);
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  static PassReceipt _receipt(Map<String, dynamic> row) => PassReceipt(
    paymentId: (row['payment_id'] as num).toInt(),
    plate: row['plate'] as String,
    amount: (row['amount'] as num).toInt(),
    paymentMethod: row['payment_method'] as String,
    // Read as UTC so that no daylight saving rule of this device moves it.
    paidAt: DateTime.parse('${row['paid_at_local']}Z'),
    dueDate: _date(row['due_date']),
    period: _period(_date(row['period_start']), _date(row['period_end'])),
    registeredBy: row['registered_by'] as String?,
    voided: row['voided'] as bool,
  );

  static PassPeriod? _period(DateTime? start, DateTime? end) =>
      start == null || end == null ? null : (start: start, end: end);

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.parse(value as String);
}
