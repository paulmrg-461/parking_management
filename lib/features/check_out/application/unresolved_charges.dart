import 'dart:async';

import '../../../core/receipt/payment_method.dart';
import '../../../core/sync/client_ref.dart';
import '../../../core/sync/write_attempt.dart';
import '../domain/entities/held_charge.dart';
import '../domain/entities/submitted_charge.dart';
import '../domain/repositories/held_charge_store.dart';
import 'best_effort.dart';
import 'check_out_attempt.dart';
import 'checkout_choice.dart';

/// A session and the lot its settlement was opened in.
typedef ChargeTarget = ({int sessionId, int? lotId});

/// A confirmed charge: what the operator chose and the key it was sent with.
class UnresolvedCharge {
  const UnresolvedCharge._({
    required this.target,
    required this.attempt,
    required this.choice,
    required this.plate,
    required this.since,
    this.customerLost = false,
  });

  UnresolvedCharge._restored(HeldCharge held)
    : this._(
        target: (
          sessionId: held.charge.sessionId,
          lotId: held.charge.attempt.lotId,
        ),
        attempt: held.charge.attempt,
        choice: _choiceOf(held.charge),
        plate: held.plate,
        since: held.since,
        customerLost: held.hadCustomer,
      );

  final ChargeTarget target;
  final WriteAttempt attempt;
  final CheckoutChoice choice;
  final String plate;
  final DateTime since;

  /// The buyer data typed with it did not survive a restart.
  final bool customerLost;

  SubmittedCharge get submitted => SubmittedCharge(
    sessionId: target.sessionId,
    attempt: attempt,
    paymentMethod: choice.method.wire,
    cardType: choice.cardType?.wire,
    cashReceived: choice.cashReceived,
    discountAmount: choice.discountAmount,
    discountReason: choice.discountReason,
    lostTicket: choice.lostTicket,
    lostTicketReason: choice.lostTicketReason,
  );

  static CheckoutChoice _choiceOf(SubmittedCharge charge) => CheckoutChoice(
    method: paymentMethodFromWire(charge.paymentMethod),
    cardType: cardTypeFromWire(charge.cardType),
    cashReceived: charge.cashReceived,
    discountAmount: charge.discountAmount,
    discountReason: charge.discountReason,
    lostTicket: charge.lostTicket,
    lostTicketReason: charge.lostTicketReason,
  );
}

/// The charges without a known outcome. The same choice for the same session
/// is a retry and keeps its key; any other choice is a new attempt, and the
/// earlier ones stay because one of them may have been paid. A session closes
/// once, so their keys can only be answered with its receipt.
///
/// They are kept in memory and, best effort, in a [HeldChargeStore] that
/// outlives the page and the app: a store that fails or hangs only loses the
/// recovery, never a charge.
class UnresolvedCharges {
  UnresolvedCharges({
    this._newKey = newClientRef,
    this._store,
    this._clock = DateTime.now,
  });

  /// Far more than a desk leaves unresolved; forgetting the oldest one only
  /// loses the chance to show its receipt again.
  static const capacity = 20;

  /// The customer is waiting: a slow disk is not worth more than this.
  static const storePatience = Duration(seconds: 1);

  final String Function() _newKey;
  final HeldChargeStore? _store;
  final DateTime Function() _clock;
  final _held = <String, UnresolvedCharge>{};

  /// Adds the charges of [lotId] stored by an earlier page.
  Future<void> restore(int? lotId) async {
    final store = _store;
    if (store == null || lotId == null) {
      return;
    }
    final stored = await bestEffort(
      () => store.read(lotId).timeout(storePatience),
    );
    final known = Map.of(_held);
    _held.clear();
    for (final held in stored ?? const <HeldCharge>[]) {
      final charge = UnresolvedCharge._restored(held);
      _held[checkOutAttemptOf(charge.target, charge.choice)] = charge;
    }
    _held.addAll(known);
  }

  /// Call it BEFORE the first request, never from a `catch`.
  Future<UnresolvedCharge> hold(
    ChargeTarget target,
    CheckoutChoice choice, {
    String plate = '',
  }) async {
    final identity = checkOutAttemptOf(target, choice);
    final earlier = _held.remove(identity);
    while (_held.length >= capacity) {
      _held.remove(_held.keys.first);
    }
    final charge = _held[identity] = UnresolvedCharge._(
      target: target,
      attempt:
          earlier?.attempt ??
          WriteAttempt(clientRef: _newKey(), lotId: target.lotId),
      choice: choice,
      plate: plate,
      since: earlier?.since ?? _clock(),
    );
    await _save(charge, hadCustomer: choice.fiscalCustomer != null);
    return charge;
  }

  /// Latest first.
  List<UnresolvedCharge> of(ChargeTarget target) => [
    for (final charge in _held.values)
      if (charge.target == target) charge,
  ].reversed.toList();

  /// One charge per session of [lotId], the latest.
  List<UnresolvedCharge> sessionsIn(int? lotId) => {
    for (final charge in _held.values)
      if (charge.target.lotId == lotId) charge.target: charge,
  }.values.toList();

  /// The outbox holds [charge] from now on.
  void release(UnresolvedCharge charge) =>
      _forget((held) => held.attempt == charge.attempt);

  /// The session of [target] has its receipt, or it was closed by somebody
  /// else and there is none.
  void resolve(ChargeTarget target) => _forget((held) => held.target == target);

  /// [charge] was paid but nobody saw its receipt, so it stays recoverable.
  /// Its invoice was dealt with.
  Future<void> keepUnseen(UnresolvedCharge charge) =>
      _save(charge, hadCustomer: false);

  void _forget(bool Function(UnresolvedCharge held) matches) {
    final refs = [
      for (final held in _held.values)
        if (matches(held)) held.attempt.clientRef,
    ];
    _held.removeWhere((_, held) => matches(held));
    unawaited(bestEffort<void>(() async => _store?.remove(refs)));
  }

  Future<void> _save(UnresolvedCharge charge, {required bool hadCustomer}) =>
      bestEffort<void>(
        () async => _store
            ?.save(
              HeldCharge(
                charge: charge.submitted,
                plate: charge.plate,
                since: charge.since,
                hadCustomer: hadCustomer,
              ),
            )
            .timeout(storePatience),
      );
}
