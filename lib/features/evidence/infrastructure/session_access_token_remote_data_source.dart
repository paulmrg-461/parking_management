import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/supabase_error_mapper.dart';

abstract class SessionAccessTokenRemoteDataSource {
  Future<String> tokenFor(int sessionId);
}

class SupabaseSessionAccessTokenRemoteDataSource
    implements SessionAccessTokenRemoteDataSource {
  SupabaseSessionAccessTokenRemoteDataSource(this._client);

  final SupabaseClient _client;

  @override
  Future<String> tokenFor(int sessionId) async {
    try {
      final token = await _client.rpc<dynamic>(
        'session_access_token',
        params: {'p_session_id': sessionId},
      );
      return token is String ? token : throw const FormatException('token');
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }
}
