import 'package:supabase_flutter/supabase_flutter.dart';

/// What the server stored under [key], one of the caller's own idempotency
/// keys (`stored_write_result`, migration 0194): null when there is nothing to
/// tell about it any more. It writes nothing.
Future<Map<String, dynamic>?> storedWriteResult(
  SupabaseClient client,
  String key,
) async {
  final result = await client.rpc(
    'stored_write_result',
    params: {'p_key': key},
  );
  return result == null ? null : Map<String, dynamic>.from(result as Map);
}
