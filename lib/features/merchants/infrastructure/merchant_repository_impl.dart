import '../../../core/fare/fare_quote.dart';
import '../../../core/sync/client_ref.dart';
import '../domain/entities/merchant.dart';
import '../domain/entities/merchant_settlement.dart';
import '../domain/repositories/merchant_repository.dart';
import 'merchant_remote_data_source.dart';

class MerchantRepositoryImpl implements MerchantRepository {
  MerchantRepositoryImpl(this._remote);

  final MerchantRemoteDataSource _remote;

  @override
  Future<List<Merchant>> list() => _remote.list();

  @override
  Future<List<Merchant>> listActive() => _remote.listActive();

  @override
  Future<({Merchant merchant, MerchantCredentials? credentials})> save(
    MerchantDraft draft,
  ) => _remote.save(draft);

  @override
  Future<MerchantCredentials> resetCredentials(
    int merchantId, {
    bool rotateToken = false,
  }) => _remote.resetCredentials(merchantId, rotateToken: rotateToken);

  @override
  Future<void> delete(int merchantId) => _remote.delete(merchantId);

  @override
  Future<int> loadPolicy() => _remote.loadPolicy();

  @override
  Future<int> savePolicy(int maxPerSession) => _remote.savePolicy(maxPerSession);

  /// The pending desk validation (merchant + session) and its idempotency
  /// key: reused when the desk retries after an error/timeout, dropped after
  /// a success or a revoke, so a lost response never validates twice and a
  /// later re-validation is never answered with a stale replay.
  ({String attempt, String key})? _pendingValidation;

  @override
  Future<FareQuote> addValidation({
    required int merchantId,
    required int sessionId,
  }) async {
    final key = _validationKeyFor('$merchantId|$sessionId');
    final quote = await _remote.addValidation(
      merchantId: merchantId,
      sessionId: sessionId,
      idempotencyKey: key,
    );
    _pendingValidation = null;
    return quote;
  }

  String _validationKeyFor(String attempt) {
    final pending = _pendingValidation;
    if (pending != null && pending.attempt == attempt) {
      return pending.key;
    }
    final key = newClientRef();
    _pendingValidation = (attempt: attempt, key: key);
    return key;
  }

  @override
  Future<void> revokeValidation({
    required int validationId,
    required String reason,
  }) async {
    _pendingValidation = null;
    await _remote.revokeValidation(validationId: validationId, reason: reason);
  }

  @override
  Future<MerchantSettlement> settlement({
    required DateTime start,
    required DateTime end,
  }) => _remote.settlement(start: start, end: end);
}
