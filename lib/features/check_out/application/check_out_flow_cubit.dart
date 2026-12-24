import 'dart:async';
import 'dart:collection';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/receipt/payment_method.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/attempt_key.dart';
import '../../../core/sync/client_ref.dart';
import '../../../core/sync/write_attempt.dart';
import '../../invoicing/application/fiscal_config_loader.dart';
import '../../invoicing/domain/entities/fiscal_outcome.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../loyalty/domain/entities/loyalty_choice.dart';
import '../../merchants/domain/entities/merchant.dart';
import '../domain/entities/check_out_preview.dart';
import '../domain/entities/check_out_receipt.dart';
import '../domain/entities/open_session.dart';
import 'best_effort.dart';
import 'check_out_attempt.dart';
import 'check_out_cubit.dart';
import 'check_out_follow_up.dart';
import 'check_out_preferences.dart';
import 'checkout_choice.dart';
import 'desk_options_service.dart';

part 'check_out_flow_state.dart';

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
    String Function() newKey = newClientRef,
    String Function() newPaymentKey = newClientRef,
  }) : _photosKey = AttemptKey(newKey),
       _merchantKey = AttemptKey(newKey),
       _paymentKeys = AttemptKeys(newKey: newPaymentKey),
       super(const CheckOutFlowIdle());

  final CheckOutCubit _sessions;
  final DeskOptionsService _desk;
  final CheckOutFollowUp _followUp;
  final int? Function() _activeLot;
  final FiscalConfigLoader? _fiscalConfig;
  final CheckOutPreferences? _preferences;
  final bool Function() _isOnline;

  /// Upload reference of the exit photos: stable while the same session is
  /// retried, never lent to another one.
  final AttemptKey _photosKey;

  /// Idempotency key of the agreement being applied (merchant + session): a
  /// lost response never validates twice, and a success, a revoke or a cancel
  /// ends the attempt so a later one is not answered with a stale replay.
  final AttemptKey _merchantKey;

  /// Idempotency keys of the charges without a known outcome. A key is only
  /// released by a receipt: a session closes once, so the server can answer it
  /// with nothing but the receipt of that same charge. A rejection keeps it,
  /// because "already closed" may be the first call still being committed. Once
  /// a charge is queued, the outbox entry holds its key.
  final AttemptKeys _paymentKeys;

  /// Receipts completed while the next car is being charged; they wait for
  /// that settlement instead of interrupting it.
  final _finished = Queue<CheckOutOutcome>();

  /// Last method the server confirmed, so a fleet that always pays the same
  /// way does not re-pick it every time.
  late PaymentMethod? _lastMethod = _preferences?.readLastMethod();

  static bool _alwaysOnline() => true;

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
    final session = ready.session;
    emit(CheckOutFlowPaying(session.id));
    final photos = _photosOf(choice, session.id);
    switch (await _charge(ready, choice)) {
      case SubmissionSucceeded<CheckOutReceipt>(:final result):
        _confirmPaid(result, choice.method);
        await _finish(result, ready: ready, choice: choice, photos: photos);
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
    final preview = await bestEffort(() => _sessions.preview(session.id));
    final merchants = await bestEffort(_desk.activeMerchants);
    final fiscal = await bestEffort(() async => _fiscalConfig?.load());
    emit(
      CheckOutFlowReady(
        session: session,
        lotId: lotId,
        initialMethod: _initialMethod(preview),
        online: _isOnline(),
        preview: preview,
        merchants: merchants ?? const [],
        fiscal: fiscal,
        loyaltyEnabled: _desk.hasLoyalty,
      ),
    );
  }

  /// A remembered monthly pass is meaningless without an active pass (the
  /// server would reject it), so it falls back to cash.
  PaymentMethod _initialMethod(CheckOutPreview? preview) {
    if (preview?.hasPass ?? false) {
      return PaymentMethod.monthlyPass;
    }
    final last = _lastMethod;
    return last == null || last == PaymentMethod.monthlyPass
        ? PaymentMethod.cash
        : last;
  }

  /// The reference exists BEFORE the payment, so every retry shares it.
  ExitPhotos? _photosOf(CheckoutChoice choice, int sessionId) =>
      choice.exitPhotos.isEmpty
      ? null
      : (files: choice.exitPhotos, clientRef: _photosKey.keyFor('$sessionId'));

  Future<Submission?> _charge(
    CheckOutFlowReady ready,
    CheckoutChoice choice,
  ) async {
    final session = ready.session;
    final lotId = ready.lotId;
    final attempt = checkOutAttemptOf((
      sessionId: session.id,
      lotId: lotId,
    ), choice);
    final outcome = await _sessions.checkOut(
      session.id,
      attempt: WriteAttempt(
        clientRef: _paymentKeys.keyFor(attempt),
        lotId: lotId,
      ),
      session: session,
      paymentMethod: choice.method.wire,
      discountAmount: choice.discountAmount,
      discountReason: choice.discountReason,
      lostTicket: choice.lostTicket,
      lostTicketReason: choice.lostTicketReason,
      cardType: choice.cardType?.wire,
      cashReceived: choice.cashReceived,
    );
    if (outcome is SubmissionSucceeded) {
      _paymentKeys.release(attempt);
    }
    return outcome;
  }

  void _confirmPaid(CheckOutReceipt receipt, PaymentMethod method) {
    _photosKey.clear();
    _lastMethod = method;
    unawaited(_preferences?.writeLastMethod(method));
    emit(CheckOutFlowFinishing(receipt));
    _deliverFinished();
  }

  Future<void> _finish(
    CheckOutReceipt receipt, {
    required CheckOutFlowReady ready,
    required CheckoutChoice choice,
    required ExitPhotos? photos,
  }) async {
    final outcome = await _followUp(
      receipt,
      photos: photos,
      fiscal: ready.fiscal,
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
