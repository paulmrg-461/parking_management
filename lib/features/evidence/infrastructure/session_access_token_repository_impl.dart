import '../domain/repositories/session_access_token_repository.dart';
import 'session_access_token_remote_data_source.dart';

class SessionAccessTokenRepositoryImpl implements SessionAccessTokenRepository {
  SessionAccessTokenRepositoryImpl(this._remote);

  final SessionAccessTokenRemoteDataSource _remote;

  @override
  Future<String> tokenFor(int sessionId) => _remote.tokenFor(sessionId);
}
