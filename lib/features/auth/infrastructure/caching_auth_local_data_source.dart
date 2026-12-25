import '../../../core/storage/local_copy.dart';
import '../domain/entities/auth_session.dart';
import 'auth_local_data_source.dart';

/// Decorator that keeps the current session in memory so every HTTP request
/// (via `AuthInterceptor`) does not hit Hive. The cache is refreshed on
/// login (`saveSession`) and invalidated on logout (`clearSession`).
class CachingAuthLocalDataSource implements AuthLocalDataSource {
  CachingAuthLocalDataSource(this._inner);

  final AuthLocalDataSource _inner;
  bool _loaded = false;
  AuthSession? _session;

  @override
  Future<void> saveSession(AuthSession session) async {
    _remember(session);
    // A device that cannot store it signs in again after a restart, which is
    // better than nobody being able to work.
    await keepCopy(() => _inner.saveSession(session));
  }

  @override
  Future<AuthSession?> readSession() async {
    if (!_loaded) {
      _remember(await readCopy(_inner.readSession));
    }
    return _session;
  }

  @override
  Future<void> clearSession() async {
    _remember(null);
    await _inner.clearSession();
  }

  /// Current bearer token without touching Hive on every call.
  Future<String?> currentToken() async => (await readSession())?.token;

  void _remember(AuthSession? session) {
    _session = session;
    _loaded = true;
  }
}
