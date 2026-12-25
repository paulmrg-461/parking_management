part of 'check_out_flow_cubit.dart';

/// One charge, from the tapped row to its receipt.
sealed class CheckOutFlowState extends Equatable {
  const CheckOutFlowState();

  /// A settlement is being prepared, confirmed or paid: a double tap or a
  /// second scan must not start another one.
  bool get isBusy => false;

  /// Session waiting on the server: its charge button shows progress.
  int? get openingSessionId => null;

  @override
  List<Object?> get props => const [];
}

final class CheckOutFlowIdle extends CheckOutFlowState {
  const CheckOutFlowIdle();
}

/// Resolving a plate (no [sessionId] yet) or loading the settlement.
final class CheckOutFlowLoading extends CheckOutFlowState {
  const CheckOutFlowLoading({this.sessionId});

  final int? sessionId;

  @override
  bool get isBusy => true;

  @override
  int? get openingSessionId => sessionId;

  @override
  List<Object?> get props => [sessionId];
}

/// No single open session matches the scanned or typed [plate].
final class CheckOutFlowNotFound extends CheckOutFlowState {
  const CheckOutFlowNotFound(this.plate);

  final String plate;

  @override
  List<Object?> get props => [plate];
}

/// The settlement can be confirmed.
final class CheckOutFlowReady extends CheckOutFlowState {
  const CheckOutFlowReady({
    required this.session,
    required this.lotId,
    required this.initialMethod,
    required this.online,
    this.adminOnly = const {},
    this.preview,
    this.merchants = const [],
    this.fiscal,
    this.loyaltyEnabled = false,
  });

  final OpenSession session;

  /// Lot that was active when the settlement was opened.
  final int? lotId;
  final PaymentMethod initialMethod;

  /// Methods this user may not close the session with.
  final Set<PaymentMethod> adminOnly;
  final bool online;

  /// Null when the fare could not be estimated.
  final CheckOutPreview? preview;
  final List<Merchant> merchants;
  final FiscalConfig? fiscal;
  final bool loyaltyEnabled;

  bool get offersReward => loyaltyEnabled && preview?.quote?.reward != null;

  CheckOutFlowReady withPreview(CheckOutPreview preview) => CheckOutFlowReady(
    session: session,
    lotId: lotId,
    initialMethod: initialMethod,
    adminOnly: adminOnly,
    online: online,
    preview: preview,
    merchants: merchants,
    fiscal: fiscal,
    loyaltyEnabled: loyaltyEnabled,
  );

  @override
  bool get isBusy => true;

  @override
  List<Object?> get props => [
    session,
    lotId,
    initialMethod,
    adminOnly,
    online,
    preview,
    merchants,
    fiscal,
    loyaltyEnabled,
  ];
}

final class CheckOutFlowPaying extends CheckOutFlowState {
  const CheckOutFlowPaying(this.sessionId);

  final int sessionId;

  @override
  bool get isBusy => true;

  @override
  int? get openingSessionId => sessionId;

  @override
  List<Object?> get props => [sessionId];
}

/// Paid; photos, fiscal document and links are still being completed. The
/// desk can already charge the next car.
final class CheckOutFlowFinishing extends CheckOutFlowState {
  const CheckOutFlowFinishing(this.receipt);

  final CheckOutReceipt receipt;

  @override
  List<Object?> get props => [receipt];
}

final class CheckOutFlowDone extends CheckOutFlowState {
  const CheckOutFlowDone(this.outcome);

  final CheckOutOutcome outcome;

  @override
  List<Object?> get props => [outcome];
}

/// The charge was rejected; nothing was paid.
final class CheckOutFlowFailed extends CheckOutFlowState {
  const CheckOutFlowFailed(this.message, {this.failure});

  CheckOutFlowFailed.of(Failure failure)
    : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}
