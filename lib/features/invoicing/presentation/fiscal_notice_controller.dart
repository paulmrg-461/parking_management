import 'package:flutter/foundation.dart';

import '../domain/entities/fiscal_outcome.dart';

/// The invoice of one saved payment while its notice is open. The receipt
/// dialogs share it, so a retry shows in all of them and runs once at a time.
///
/// Nothing disposes it: a retry may still answer after the dialog closed.
class FiscalNoticeController extends ChangeNotifier {
  FiscalNoticeController(this._outcome, {required this._send});

  final Future<FiscalOutcome> Function(FiscalRequest request) _send;

  FiscalOutcome _outcome;
  bool _retrying = false;
  bool _retried = false;

  FiscalOutcome get outcome => _outcome;
  bool get retrying => _retrying;

  /// A retry that worked is also shown, so the operator sees how it ended.
  bool get visible => _outcome.needsAttention || _retried;

  Future<void> retry() async {
    final current = _outcome;
    if (_retrying || current is! FiscalNotIssued || !current.canRetry) {
      return;
    }
    _retrying = true;
    notifyListeners();
    try {
      _outcome = await _send(current.request);
      _retried = true;
    } finally {
      _retrying = false;
      notifyListeners();
    }
  }
}
