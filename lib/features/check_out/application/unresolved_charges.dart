import '../../../core/receipt/payment_method.dart';
import '../../../core/sync/client_ref.dart';
import '../../../core/sync/write_attempt.dart';
import '../domain/entities/submitted_charge.dart';
import 'check_out_attempt.dart';
import 'checkout_choice.dart';

/// A session and the lot its settlement was opened in.
typedef ChargeTarget = ({int sessionId, int? lotId});

/// A confirmed charge: what the operator chose and the key it was sent with.
class UnresolvedCharge {
  const UnresolvedCharge._(this._target, this.attempt, this.choice);

  final ChargeTarget _target;
  final WriteAttempt attempt;
  final CheckoutChoice choice;

  SubmittedCharge get submitted => SubmittedCharge(
    sessionId: _target.sessionId,
    attempt: attempt,
    paymentMethod: choice.method.wire,
    cardType: choice.cardType?.wire,
    cashReceived: choice.cashReceived,
    discountAmount: choice.discountAmount,
    discountReason: choice.discountReason,
    lostTicket: choice.lostTicket,
    lostTicketReason: choice.lostTicketReason,
  );
}

/// The charges without a known outcome, in memory. The same choice for the
/// same session is a retry and keeps its key; any other choice is a new
/// attempt, and the earlier ones stay because one of them may have been paid.
/// A session closes once, so their keys can only be answered with its receipt.
class UnresolvedCharges {
  UnresolvedCharges([this._newKey = newClientRef]);

  /// Far more than a desk leaves unresolved; forgetting the oldest one only
  /// loses the chance to show its receipt again.
  static const capacity = 20;

  final String Function() _newKey;
  final _held = <String, UnresolvedCharge>{};

  /// Call it BEFORE the first request, never from a `catch`.
  UnresolvedCharge hold(ChargeTarget target, CheckoutChoice choice) {
    final identity = checkOutAttemptOf(target, choice);
    final attempt =
        _held.remove(identity)?.attempt ??
        WriteAttempt(clientRef: _newKey(), lotId: target.lotId);
    if (_held.length >= capacity) {
      _held.remove(_held.keys.first);
    }
    return _held[identity] = UnresolvedCharge._(target, attempt, choice);
  }

  /// Latest first.
  List<UnresolvedCharge> of(ChargeTarget target) => [
    for (final charge in _held.values)
      if (charge._target == target) charge,
  ].reversed.toList();

  /// The outbox holds [charge] from now on.
  void release(UnresolvedCharge charge) =>
      _held.removeWhere((_, held) => held.attempt == charge.attempt);

  /// The session of [target] has its receipt.
  void resolve(ChargeTarget target) =>
      _held.removeWhere((_, held) => held._target == target);
}
