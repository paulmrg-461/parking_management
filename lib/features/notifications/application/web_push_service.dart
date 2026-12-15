/// Browser push (VAPID). In-app notifications never depend on it: they arrive
/// through Realtime; this only adds OS-level notifications when the operator
/// enables them on a browser.
abstract class WebPushService {
  /// Whether this platform can subscribe at all (web + VAPID key configured).
  bool get supported;

  Future<bool> isEnabled();

  /// Registers the service worker, asks for permission and stores the
  /// endpoint. `false` when the browser denies it.
  Future<bool> enable();

  Future<void> disable();
}

class NoopWebPushService implements WebPushService {
  const NoopWebPushService();

  @override
  bool get supported => false;

  @override
  Future<bool> isEnabled() async => false;

  @override
  Future<bool> enable() async => false;

  @override
  Future<void> disable() async {}
}
