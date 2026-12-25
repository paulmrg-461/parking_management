import 'dart:async';

/// Returns a new access token, or null when there is none.
typedef TokenRenewer = Future<String?> Function();

/// Renews the access token when the server says it expired.
///
/// The SDK renews by the clock of the device. On a device that runs late the
/// token looks valid for hours after the server stopped taking it, and every
/// call fails until someone signs in again.
///
/// Concurrent calls share one renewal, and a renewal that did not help is not
/// repeated before [minInterval].
class TokenRenewal {
  TokenRenewal(this._renew, {this.minInterval = const Duration(minutes: 1)});

  static final _expired = RegExp(
    r'JWT expired|PGRST303|"exp\\?" claim|UNAUTHORIZED_',
  );

  final TokenRenewer _renew;
  final Duration minInterval;

  // Not the clock of the device: it is the one that cannot be trusted.
  final _sinceLast = Stopwatch();
  Future<String?>? _running;
  String? _latest;

  static bool isExpiredAnswer(int status, String body) =>
      (status == 400 || status == 401 || status == 403) &&
      _expired.hasMatch(body);

  /// The token to use instead of [rejected], or null when there is none.
  Future<String?> insteadOf(String rejected) async {
    final running = _running;
    if (running != null) {
      return running;
    }
    if (_sinceLast.isRunning && _sinceLast.elapsed < minInterval) {
      return _latest == rejected ? null : _latest;
    }
    return _running = _attempt().whenComplete(() => _running = null);
  }

  Future<String?> _attempt() async {
    _latest = null;
    try {
      return _latest = await _renew();
    } on Object {
      return null;
    } finally {
      _sinceLast
        ..reset()
        ..start();
    }
  }
}
