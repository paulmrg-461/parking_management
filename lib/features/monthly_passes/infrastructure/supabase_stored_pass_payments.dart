import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/stored_write_result.dart';
import '../domain/entities/monthly_pass_payment.dart';
import '../domain/repositories/stored_pass_payments.dart';
import 'compact_pass_payment.dart';

class SupabaseStoredPassPayments implements StoredPassPayments {
  SupabaseStoredPassPayments(this._client);

  final SupabaseClient _client;

  @override
  Future<MonthlyPassPayment?> find(int id, List<String> heldKeys) async {
    for (final key in heldKeys) {
      final stored = await storedWriteResult(_client, key);
      if (stored != null && stored['id'] == id) {
        return compactPassPayment(stored);
      }
    }
    return null;
  }
}
