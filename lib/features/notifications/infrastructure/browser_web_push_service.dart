import '../application/web_push_service.dart';
import '../domain/entities/web_push_subscription.dart';
import '../domain/repositories/web_push_repository.dart';
import 'web_push/web_push_registrar.dart';

/// Browser implementation of [WebPushService] (VAPID + service worker).
/// Lives in infrastructure because it owns the platform registrar and the
/// push repository.
class BrowserWebPushService implements WebPushService {
  BrowserWebPushService(this._registrar, this._repository, this._vapidKey);

  final WebPushRegistrar _registrar;
  final WebPushRepository _repository;
  final String _vapidKey;

  @override
  bool get supported => _vapidKey.isNotEmpty;

  @override
  Future<bool> isEnabled() async {
    if (!supported) {
      return false;
    }
    final existing = await _registrar.current();
    if (existing == null) {
      return false;
    }
    // Re-saving keeps the row owned by the user who just signed in, which
    // matters when several operators share one browser.
    await _save(existing);
    return true;
  }

  @override
  Future<bool> enable() async {
    if (!supported) {
      return false;
    }
    final subscription = await _registrar.subscribe(_vapidKey);
    if (subscription == null) {
      return false;
    }
    return _save(subscription);
  }

  @override
  Future<void> disable() async {
    final existing = await _registrar.current();
    await _registrar.unsubscribe();
    if (existing != null) {
      await _repository.remove(existing.endpoint);
    }
  }

  Future<bool> _save(WebPushSubscription subscription) async {
    try {
      await _repository.save(subscription);
      return true;
    } catch (_) {
      return false;
    }
  }
}
