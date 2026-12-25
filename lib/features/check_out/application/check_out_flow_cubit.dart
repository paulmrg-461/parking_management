import 'dart:async';
import 'dart:collection';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/receipt/payment_method.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/attempt_key.dart';
import '../../../core/sync/client_ref.dart';
import '../../invoicing/application/fiscal_config_loader.dart';
import '../../invoicing/domain/entities/fiscal_outcome.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../loyalty/domain/entities/loyalty_choice.dart';
import '../../merchants/domain/entities/merchant.dart';
import '../domain/entities/check_out_preview.dart';
import '../domain/entities/check_out_receipt.dart';
import '../domain/entities/open_session.dart';
import 'best_effort.dart';
import 'check_out_cubit.dart';
import 'check_out_follow_up.dart';
import 'check_out_preferences.dart';
import 'checkout_choice.dart';
import 'desk_options_service.dart';
import 'unresolved_charges.dart';

part 'check_out_flow_state.dart';

/// How a charge ended and the choice it was paid with, which is an earlier one
/// when that was the charge the server had stored.
typedef _Settlement = ({Submission? outcome, CheckoutChoice choice});

/// Orchestrates one charge: load the settlement, apply agreements and
/// rewards, pay (through [CheckOutCubit], which owns the list and reports the
/// outcome) and complete the receipt. The page renders the state and shows
/// the dialogs.
class CheckOutFlowCubit extends ResilientCubit<CheckOutFlowState> {
  CheckOutFlowCubit({
    required this._sessions,
    required this._desk,
    required this._followUp,
    required this._activeLot,
    this._fiscalConfig,
    this._preferences,
    this._isOnline = _alwaysOnline,
    this._isLotAdmin = _neverAdmin,
    String Function() newKey = newClientRef,
    String Function() newPaymentKey = newClientRef,
  }) : _photosKey = AttemptKey(newKey),
       _merchantKey = AttemptKey(newKey),
       _unresolved = UnresolvedCharges(newPaymentKey),
       super(const CheckOutFlowIdle());

  final CheckOutCubit _sessions;
  final DeskOptionsService _desk;
  final CheckOutFollowUp _followUp;
  final int? Function() _activeLot;
  final FiscalConfigLoader? _fiscalConfig;
  final CheckOutPreferences? _preferences;
  final bool Function() _isOnline;

  /// Effective role in the active lot, the one a settlement is opened in.
  final bool Function() _isLotAdmin;

  /// Upload reference of the exit photos: stable while the same session is
  /// retried, never lent to another one.
  final AttemptKey _photosKey;

  /// Idempotency key of the agreement being applied (merchant + session): a
  /// lost response never validates twice, and a success, a revoke or a cancel
  /// ends the attempt so a later one is not answered with a stale replay.
  final AttemptKey _merchantKey;

  /// Charges without a known outcome. Only a receipt ends them: a rejection
  /// does not, because "already closed" may be the first call still being
  /// committed. Once a charge is queued, the outbox entry holds its key.
  final UnresolvedCharges _unresolved;

  /// Receipts completed while the next car is being charged; they wait for
  /// that settlement instead of interrupting it.
  final _finished = Queue<CheckOutOutcome>();

  /// Last method the server confirmed, so a fleet that always pays the same
  /// way does not re-pick it every time.
  late PaymentMethod? _lastMethod = _preferences?.readLastMethod();

  static bool _alwaysOnline() => true;

  static bool _neverAdmin() => false;

  /// Opens the only open session of a scanned or typed [plate].
  Future<void> openPlate(String plate) async {
    if (state.isBusy) {
      return;
    }
    emit(const CheckOutFlowLoading());
    final session = await bestEffort(() => _sessions.resolvePlate(plate));
    if (session == null) {
      emit(CheckOutFlowNotFound(plate));
      _deliverFinished();
      return;
    }
    await _prepare(session);
  }

  Future<void> open(OpenSession session) async {
    if (!state.isBusy) {
      await _prepare(session);
    }
  }

  /// The operator closed the settlement without charging.
  void cancel() {
    if (state is CheckOutFlowReady) {
      _merchantKey.clear();
      emit(const CheckOutFlowIdle());
      _deliverFinished();
    }
  }

  Future<void> pay(CheckoutChoice choice) async {
    final ready = state;
    if (ready is! CheckOutFlowReady) {
      return;
    }
    emit(CheckOutFlowPaying(ready.session.id));
    if (choice.exitPhotos.isNotEmpty) {
      // Reserved BEFORE the payment, so every retry shares the reference.
      _photosKey.keyFor('${ready.session.id}');
    }
    await _deliver(await _charge(ready, choice), ready.fiscal);
  }

  Future<void> _deliver(_Settlement settlement, FiscalConfig? fiscal) async {
    switch (settlement.outcome) {
      case SubmissionSucceeded<CheckOutReceipt>(:final result):
        final choice = settlement.choice;
        final photos = _photosOf(choice, result.id);
        _confirmPaid(result, choice.method);
        await _finish(result, fiscal: fiscal, choice: choice, photos: photos);
      case SubmissionFailed(:final message, :final failure):
        emit(CheckOutFlowFailed(message, failure: failure));
        _deliverFinished();
      default:
        emit(const CheckOutFlowIdle());
        _deliverFinished();
    }
  }

  /// Sends the document of a paid session again, with the same customer data.
  Future<FiscalOutcome> retryFiscal(FiscalRequest request) async =>
      await _followUp.issueFiscal?.retry(
        request,
        onUnexpected: reportUnexpected,
      ) ??
      const FiscalNotApplicable();

  /// Adds an agreement to the open settlement and returns its new preview.
  Future<CheckOutPreview> applyMerchant(int merchantId) =>
      _change((sessionId) async {
        final key = _merchantKey.keyFor('$merchantId|$sessionId');
        await _desk.addValidation(
          merchantId: merchantId,
          sessionId: sessionId,
          idempotencyKey: key,
        );
        _merchantKey.release(key);
      });

  Future<CheckOutPreview> revokeMerchant(int validationId, String reason) =>
      _change((_) {
        _merchantKey.clear();
        return _desk.revokeValidation(
          validationId: validationId,
          reason: reason,
        );
      });

  Future<CheckOutPreview> chooseLoyalty(LoyaltyChoice choice) => _change(
    (sessionId) => _desk.chooseLoyalty(sessionId: sessionId, choice: choice),
  );

  Future<void> _prepare(OpenSession session) async {
    // The settlement belongs to the lot it was opened in.
    final lotId = _activeLot();
    emit(CheckOutFlowLoading(sessionId: session.id));
    if (await _recoverClosed((sessionId: session.id, lotId: lotId))) {
      return;
    }
    final preview = await bestEffort(() => _sessions.preview(session.id));
    final merchants = await bestEffort(_desk.activeMerchants);
    final fiscal = await bestEffort(() async => _fiscalConfig?.load());
    final adminOnly = _adminOnlyMethods(session, preview);
    emit(
      CheckOutFlowReady(
        session: session,
        lotId: lotId,
        initialMethod: _initialMethod(preview, adminOnly),
        adminOnly: adminOnly,
        online: _isOnline(),
        preview: preview,
        merchants: merchants ?? const [],
        fiscal: fiscal,
        loyaltyEnabled: _desk.hasLoyalty,
      ),
    );
  }

  /// What the server refuses to an operator (0192). Offline there is no
  /// preview, so the pass is the one the open-sessions list knew about; if it
  /// knew none, the server still applies a valid pass to any other method.
  Set<PaymentMethod> _adminOnlyMethods(
    OpenSession session,
    CheckOutPreview? preview,
  ) => _isLotAdmin()
      ? const {}
      : {
          PaymentMethod.exempt,
          if (!(preview?.hasPass ?? session.hasPass)) PaymentMethod.monthlyPass,
        };

  /// A remembered monthly pass is meaningless without an active pass, and the
  /// last one to charge on this device may have been an admin: both fall back
  /// to cash.
  PaymentMethod _initialMethod(
    CheckOutPreview? preview,
    Set<PaymentMethod> adminOnly,
  ) {
    if (preview?.hasPass ?? false) {
      return PaymentMethod.monthlyPass;
    }
    final last = _lastMethod;
    return last == null ||
            last == PaymentMethod.monthlyPass ||
            adminOnly.contains(last)
        ? PaymentMethod.cash
        : last;
  }

  ExitPhotos? _photosOf(CheckoutChoice choice, int sessionId) =>
      choice.exitPhotos.isEmpty
      ? null
      : (files: choice.exitPhotos, clientRef: _photosKey.keyFor('$sessionId'));

  Future<_Settlement> _charge(
    CheckOutFlowReady ready,
    CheckoutChoice choice,
  ) async {
    final session = ready.session;
    final target = (sessionId: session.id, lotId: ready.lotId);
    final charge = _unresolved.hold(target, choice);
    var paid = choice;
    final outcome = await _sessions.checkOut(
      session.id,
      attempt: charge.attempt,
      session: session,
      paymentMethod: choice.method.wire,
      discountAmount: choice.discountAmount,
      discountReason: choice.discountReason,
      lostTicket: choice.lostTicket,
      lostTicketReason: choice.lostTicketReason,
      cardType: choice.cardType?.wire,
      cashReceived: choice.cashReceived,
      onAlreadyClosed: (refusal) async {
        final others = [
          for (final held in _unresolved.of(target))
            if (held.attempt != charge.attempt) held,
        ];
        final (receipt, held) = await _storedReceipt(others, refusal);
        paid = _withDeskExtras(held.choice, choice);
        return receipt;
      },
    );
    if (outcome case SubmissionSucceeded<CheckOutReceipt>(:final result)) {
      result.pendingSync
          ? _unresolved.release(charge)
          : _unresolved.resolve(target);
    }
    return (outcome: outcome, choice: paid);
  }

  /// A charge whose answer was lost may have closed the session: then there is
  /// nothing to settle and its receipt is shown at once. Answers false to go
  /// on with the settlement.
  Future<bool> _recoverClosed(ChargeTarget target) async {
    final held = _unresolved.of(target);
    if (held.isEmpty || !await _sessions.isAlreadyClosed(target.sessionId)) {
      return false;
    }
    emit(CheckOutFlowPaying(target.sessionId));
    var paid = held.first.choice;
    final outcome = await _sessions.settle(target.sessionId, () async {
      final (receipt, charge) = await _storedReceipt(held, _alreadyClosed);
      paid = charge.choice;
      return receipt;
    });
    if (outcome is SubmissionSucceeded) {
      _unresolved.resolve(target);
    }
    final fiscal = await bestEffort(() async => _fiscalConfig?.load());
    await _deliver((outcome: outcome, choice: paid), fiscal);
    return true;
  }

  static const _alreadyClosed = ValidationFailure(
    'The session is already closed',
    'SessionAlreadyClosedError',
  );

  /// Asks for the receipt of each of the [charges] of a CLOSED session, with
  /// its own key and payload, so this can never charge. When the server typed
  /// a refusal for all of them somebody else closed it: [refusal] stands. Any
  /// other failure leaves the outcome unknown and is reported as it is.
  Future<(CheckOutReceipt, UnresolvedCharge)> _storedReceipt(
    List<UnresolvedCharge> charges,
    Failure refusal,
  ) async {
    for (final charge in charges) {
      try {
        return (await _sessions.storedReceipt(charge.submitted), charge);
      } on ValidationFailure catch (failure) {
        if (failure.code == null) {
          rethrow;
        }
      }
    }
    throw refusal;
  }

  /// The payment that was stored, with the photos and buyer data of the last
  /// dialog: those are only sent after the payment, so they were not yet.
  CheckoutChoice _withDeskExtras(CheckoutChoice stored, CheckoutChoice last) =>
      CheckoutChoice(
        method: stored.method,
        discountAmount: stored.discountAmount,
        discountReason: stored.discountReason,
        lostTicket: stored.lostTicket,
        lostTicketReason: stored.lostTicketReason,
        cardType: stored.cardType,
        cashReceived: stored.cashReceived,
        fiscalCustomer: last.fiscalCustomer ?? stored.fiscalCustomer,
        exitPhotos: last.exitPhotos.isEmpty
            ? stored.exitPhotos
            : last.exitPhotos,
      );

  void _confirmPaid(CheckOutReceipt receipt, PaymentMethod method) {
    _photosKey.clear();
    _lastMethod = method;
    unawaited(_preferences?.writeLastMethod(method));
    emit(CheckOutFlowFinishing(receipt));
    _deliverFinished();
  }

  Future<void> _finish(
    CheckOutReceipt receipt, {
    required FiscalConfig? fiscal,
    required CheckoutChoice choice,
    required ExitPhotos? photos,
  }) async {
    final outcome = await _followUp(
      receipt,
      photos: photos,
      fiscal: fiscal,
      customer: choice.fiscalCustomer,
      onUnexpected: reportUnexpected,
    );
    _finished.add(outcome);
    _deliverFinished();
  }

  void _deliverFinished() {
    while (!state.isBusy && _finished.isNotEmpty) {
      emit(CheckOutFlowDone(_finished.removeFirst()));
    }
  }

  /// Runs a desk [action] on the open settlement and refreshes its preview.
  /// Failures reach the caller: the dialog shows them next to the option.
  Future<CheckOutPreview> _change(
    Future<void> Function(int sessionId) action,
  ) async {
    final ready = state;
    if (ready is! CheckOutFlowReady) {
      throw const ValidationFailure('', ClientFailureCodes.unexpected);
    }
    final sessionId = ready.session.id;
    await action(sessionId);
    final preview = await _sessions.preview(sessionId);
    if (preview == null) {
      throw const NetworkFailure('Unable to refresh the preview');
    }
    final current = state;
    if (current is CheckOutFlowReady && current.session.id == sessionId) {
      emit(current.withPreview(preview));
    }
    return preview;
  }
}
