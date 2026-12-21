import '../../../core/receipt/payment_method.dart';
import '../../../core/storage/key_value_store.dart';

/// Remembers the last payment method the operator charged with. A monthly
/// pass is never preselected by the caller without an active pass.
class CheckOutPreferences {
  CheckOutPreferences(this._store);

  static const _box = 'preferences';
  static const _key = 'last_payment_method';

  final KeyValueStore _store;

  PaymentMethod? readLastMethod() {
    final stored = _store.get(_box, _key);
    return stored is String && stored.isNotEmpty
        ? paymentMethodFromWire(stored)
        : null;
  }

  Future<void> writeLastMethod(PaymentMethod method) async {
    try {
      await _store.put(_box, _key, method.wire);
    } catch (_) {
      // A preference is not worth an error dialog.
    }
  }
}
