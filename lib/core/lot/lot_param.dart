import 'package:supabase_flutter/supabase_flutter.dart';

/// `p_lot_id` for a write made in [lotId]: null while the `x-lot-id` header
/// still names that lot. It is only sent when the user switched lots before
/// the request left, because the server accepts a platform admin through the
/// header but asks for a membership when the parameter is present.
int? lotParamFor(SupabaseClient client, int? lotId) =>
    client.headers['x-lot-id'] == '$lotId' ? null : lotId;
