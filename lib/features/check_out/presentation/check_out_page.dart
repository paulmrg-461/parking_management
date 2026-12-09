import 'dart:async';

import 'package:cross_file/cross_file.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/di/injection.dart';
import '../../../core/error/failure.dart';
import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/realtime/local_activity.dart';
import '../../../core/state/submission.dart';
import '../../../core/qr/qr_decoder.dart';
import '../../../core/qr/qr_scan_page.dart';
import '../../../core/utils/elapsed.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/filter_bar.dart';
import '../../../core/widgets/error_state.dart';
import '../../evidence/presentation/receipt_evidence_url.dart';
import '../../feedback/presentation/receipt_feedback_url.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/plate_keypad.dart';
import '../../../core/widgets/search_field.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/sync_badge.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../evidence/domain/repositories/session_evidence_repository.dart';
import '../../evidence/presentation/session_evidence_sheet.dart';
import '../../../core/network/connectivity_cubit.dart';
import '../../invoicing/application/issue_fiscal_document.dart';
import '../../damage_comparison/application/attach_exit_evidence.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_resolution.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../invoicing/domain/repositories/invoicing_repository.dart';
import '../../loyalty/application/loyalty_status_cubit.dart';
import '../../loyalty/domain/entities/loyalty_status.dart';
import '../../loyalty/domain/repositories/loyalty_repository.dart';
import '../../loyalty/presentation/desk_loyalty_section.dart';
import '../../auth/application/auth_cubit.dart';
import '../../auth/domain/entities/user.dart';
import '../../plate_scanning/domain/repositories/plate_image_capture.dart';
import '../../home/application/dashboard_cubit.dart';
import '../../shifts/application/shift_cubit.dart';
import '../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../notifications/presentation/realtime_activity_listener.dart';
import '../application/check_out_cubit.dart';
import '../domain/entities/check_out_receipt.dart';
import '../../../core/receipt/payment_method.dart';
import '../../../core/storage/key_value_store.dart';
import '../domain/entities/open_session.dart';
import '../../merchants/domain/entities/merchant.dart';
import '../domain/entities/check_out_preview.dart';
import '../../pricing/domain/entities/fare_pricing.dart';
import '../../merchants/domain/repositories/merchant_repository.dart';
import '../../merchants/presentation/desk_merchant_section.dart';
import 'payment_method_dialog.dart';

/// Lists currently open parking sessions (plates resolved by the cubit),
/// lets an operator search by plate (debounced in the cubit) and close one
/// out, showing a receipt on success. Long lists page in on scroll.
class CheckOutPage extends StatefulWidget {
  const CheckOutPage({
    super.key,
    this.initialQuery,
    this.scanPlate,
    this.capture,
    this.qrDecoder,
    this.scanQr,
    this.evidenceRepository,
  });

  /// Plate to filter by (e.g. arriving from the vehicle history).
  final String? initialQuery;

  /// Plate just scanned with the shell QR action: resolve it and open its
  /// payment dialog as soon as the page mounts.
  final String? scanPlate;

  /// Camera capture + QR reader for the receipt code. Optional so tests can
  /// omit the scanner (the field still accepts a USB reader).
  final PlateImageCapture? capture;
  final QrDecoder? qrDecoder;

  /// Test seam: returns the payload the live scanner read (or null to cancel).
  final Future<String?> Function(BuildContext context)? scanQr;

  /// Injectable for widget tests; production resolves it from the locator.
  final SessionEvidenceRepository? evidenceRepository;

  @override
  State<CheckOutPage> createState() => _CheckOutPageState();
}

class _CheckOutPageState extends State<CheckOutPage> {
  FiscalConfig? _fiscalConfig;
  FiscalCustomer? _pendingFiscalCustomer;
  List<XFile> _pendingExitPhotos = const [];
  String? _exitClientRef;
  static const _prefsBox = 'preferences';
  static const _lastPaymentKey = 'last_payment_method';

  final _searchController = TextEditingController();
  PaymentMethod? _rememberedMethod;
  PaymentMethod? _pendingMethod;

  /// Session waiting on the server (fare preview or the check-out itself):
  /// its charge button shows progress. Cleared while the dialog is open.
  int? _openingSessionId;

  /// A charge flow (resolve, preview, dialog, submission) is running, so
  /// double taps or a second scan do not stack dialogs.
  bool _inFlow = false;

  void _setOpening(int? sessionId) {
    if (mounted) {
      setState(() => _openingSessionId = sessionId);
    }
  }

  @override
  void initState() {
    super.initState();
    unawaited(context.read<CheckOutCubit>().loadOpenSessions());
    _restoreRememberedMethod();
    final query = widget.initialQuery?.trim();
    if (query != null && query.isNotEmpty) {
      _searchController.text = query;
      context.read<CheckOutCubit>().search(query);
    }
    final scan = widget.scanPlate?.trim();
    if (scan != null && scan.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_resolveAndOpen(context, scan));
        }
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// The last method the operator charged with, so a fleet that always pays
  /// the same way does not re-pick it every time. A monthly pass is never
  /// preselected without an active pass (the server would reject it).
  void _restoreRememberedMethod() {
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return;
    }
    final stored = serviceLocator<KeyValueStore>().get(
      _prefsBox,
      _lastPaymentKey,
    );
    if (stored is String && stored.isNotEmpty) {
      setState(() => _rememberedMethod = paymentMethodFromWire(stored));
    }
  }

  void _chooseMethod(PaymentMethod method) {
    // Persisted only once the server confirms the check-out.
    _pendingMethod = method;
  }

  Future<void> _rememberMethod(PaymentMethod method) async {
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return;
    }
    try {
      await serviceLocator<KeyValueStore>().put(
        _prefsBox,
        _lastPaymentKey,
        method.wire,
      );
    } catch (_) {
      // A preference is not worth an error dialog.
    }
  }

  /// Another device checked a car in/out: the list must not stay stale.
  void _refreshFromActivity() {
    final cubit = context.read<CheckOutCubit>();
    if (cubit.state is CheckOutLoaded) {
      cubit.search(_searchController.text);
    } else {
      unawaited(cubit.loadOpenSessions());
    }
  }

  @override
  Widget build(BuildContext context) {
    return RealtimeActivityListener(
      onActivity: _refreshFromActivity,
      child: _scaffold(context),
    );
  }

  Widget _scaffold(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.checkOutTitle),
        actions: const [NotificationBell(), EmergencyAction(), SyncBadge()],
      ),
      body: BlocListener<CheckOutCubit, CheckOutState>(
        listenWhen: (previous, current) =>
            submissionJustFailed(
              _submissionOf(previous),
              _submissionOf(current),
            ) ||
            submissionJustSucceeded(
              _submissionOf(previous),
              _submissionOf(current),
            ),
        listener: _onSubmission,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(Space.md),
              child: FilterBar(
                summary: switch (context.watch<CheckOutCubit>().state) {
                  CheckOutLoaded(:final total, :final sessions) =>
                    context.l10n.parkedCount(total ?? sessions.length),
                  _ => null,
                },
                children: [
                  SizedBox(
                    width: 300,
                    child: SearchField(
                      label: context.l10n.searchPlate,
                      controller: _searchController,
                      onChanged: context.read<CheckOutCubit>().search,
                      onSubmitted: (value) =>
                          unawaited(_resolveAndOpen(context, value)),
                      onKeypad: () => showPlateKeypad(
                        context,
                        controller: _searchController,
                        onChanged: (value) {
                          context.read<CheckOutCubit>().search(value);
                          if (mounted) {
                            setState(() {});
                          }
                        },
                      ),
                    ),
                  ),
                  if (!kIsWeb ||
                      (widget.capture != null && widget.qrDecoder != null))
                    IconButton.filledTonal(
                      tooltip: context.l10n.checkOutScanQr,
                      onPressed: () => unawaited(_scanQr(context)),
                      icon: const Icon(Icons.qr_code_scanner),
                    ),
                ],
              ),
            ),
            const _ShiftBanner(),
            Expanded(
              child: _SessionsList(
                rememberedMethod: _rememberedMethod,
                onMethodChosen: _chooseMethod,
                onCheckOut: _startCheckout,
                canReprint: _canDiscount(context),
                openingSessionId: _openingSessionId,
                evidenceRepository: widget.evidenceRepository,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Submission? _submissionOf(CheckOutState state) =>
      state is CheckOutLoaded ? state.submission : null;

  void _onSubmission(BuildContext context, CheckOutState state) {
    switch (_submissionOf(state)) {
      case SubmissionSucceeded<CheckOutReceipt>(:final result):
        LocalActivity.remember('check_out', result.id);
        final method = _pendingMethod;
        _pendingMethod = null;
        if (method != null) {
          setState(() => _rememberedMethod = method);
          unawaited(_rememberMethod(method));
        }
        SemanticsService.announce(
          '${context.l10n.receiptDoneTitle}: ${result.plate}',
          Directionality.of(context),
        );
        unawaited(context.read<DashboardCubit>().load());
        _refreshShift(context);
        unawaited(_issueAndShowReceipt(context, result));
      case SubmissionFailed(:final message, :final failure):
        showErrorSnack(context, context.l10n.errorText(message, failure));
      default:
        break;
    }
  }

  void _refreshShift(BuildContext context) {
    try {
      unawaited(context.read<ShiftCubit>().load());
    } on ProviderNotFoundException {
      // Isolated tests may not provide the shell-level shift cubit.
    }
  }

  bool _canDiscount(BuildContext context) {
    try {
      final auth = context.read<AuthCubit>();
      return switch (auth.state) {
        AuthAuthenticated(:final session) =>
          session.user.role == UserRole.admin,
        _ => false,
      };
    } on ProviderNotFoundException {
      return false;
    }
  }

  Future<void> _startCheckout(
    BuildContext context,
    OpenSession session,
    String plate,
  ) async {
    if (_inFlow) {
      return;
    }
    _inFlow = true;
    try {
      await _runCheckout(context, session, plate);
    } finally {
      _inFlow = false;
      _setOpening(null);
    }
  }

  Future<void> _runCheckout(
    BuildContext context,
    OpenSession session,
    String plate,
  ) async {
    final cubit = context.read<CheckOutCubit>();
    _setOpening(session.id);
    final preview = await cubit.preview(session.id);
    if (!context.mounted) {
      _setOpening(null);
      return;
    }
    final merchants = await _merchantOptions(context, session.id);
    if (!context.mounted) {
      _setOpening(null);
      return;
    }
    final loyalty = _loyaltyOptions(context, session.id, preview);
    _fiscalConfig = await _fiscalConfigFor();
    _setOpening(null);
    if (!context.mounted) {
      return;
    }
    final choice = await showCheckoutDialog(
      context,
      plate: plate,
      canDiscount: _canDiscount(context),
      preview: preview,
      merchants: merchants,
      loyalty: loyalty,
      fiscal: _fiscalConfig,
      online: _online(context),
      exitPhotosEnabled: _online(context),
      capture: widget.capture,
      initialMethod: (preview?.hasPass ?? false)
          ? PaymentMethod.monthlyPass
          : _basePaymentMethod(_rememberedMethod),
    );
    if (choice == null) {
      return;
    }
    _pendingFiscalCustomer = choice.fiscalCustomer;
    _pendingExitPhotos = choice.exitPhotos;
    if (_pendingExitPhotos.isNotEmpty) {
      _exitClientRef ??= DateTime.now().microsecondsSinceEpoch.toString();
    }
    _chooseMethod(choice.method);
    _setOpening(session.id);
    await cubit.checkOut(
      session.id,
      paymentMethod: choice.method.wire,
      discountAmount: choice.discountAmount,
      discountReason: choice.discountReason,
      lostTicket: choice.lostTicket,
      lostTicketReason: choice.lostTicketReason,
      cardType: choice.cardType?.wire,
      cashReceived: choice.cashReceived,
    );
  }

  /// Desk agreements: loaded online only (a failure hides the section), and
  /// every apply/revoke refreshes the server preview.
  Future<MerchantDeskOptions?> _merchantOptions(
    BuildContext context,
    int sessionId,
  ) async {
    if (!serviceLocator.isRegistered<MerchantRepository>()) {
      return null;
    }
    final repository = serviceLocator<MerchantRepository>();
    final List<Merchant> options;
    try {
      options = await repository.listActive();
    } on Failure {
      return null;
    }
    if (options.isEmpty || !context.mounted) {
      return null;
    }
    final cubit = context.read<CheckOutCubit>();

    Future<CheckOutPreview> refresh() async {
      final updated = await cubit.preview(sessionId);
      if (updated == null) {
        throw const NetworkFailure('Unable to refresh the preview');
      }
      return updated;
    }

    return MerchantDeskOptions(
      options: options,
      apply: (merchantId) async {
        await repository.addValidation(
          merchantId: merchantId,
          sessionId: sessionId,
        );
        return refresh();
      },
      revoke: (validationId, reason) async {
        await repository.revokeValidation(
          validationId: validationId,
          reason: reason,
        );
        return refresh();
      },
    );
  }

  /// Rewards: the section only appears when the preview reports one; the
  /// choice refreshes the server preview like the agreements do.
  LoyaltyDeskOptions? _loyaltyOptions(
    BuildContext context,
    int sessionId,
    CheckOutPreview? preview,
  ) {
    if (preview?.quote?.reward == null ||
        !serviceLocator.isRegistered<LoyaltyRepository>()) {
      return null;
    }
    final repository = serviceLocator<LoyaltyRepository>();
    final cubit = context.read<CheckOutCubit>();
    return LoyaltyDeskOptions(
      choose: (choice) async {
        await repository.choose(sessionId: sessionId, choice: choice);
        final updated = await cubit.preview(sessionId);
        if (updated == null) {
          throw const NetworkFailure('Unable to refresh the preview');
        }
        return updated;
      },
    );
  }

  /// Scans the QR printed on a receipt: live camera on mobile, photo picker on
  /// web (where the USB reader is the usual path).
  Future<void> _scanQr(BuildContext context) async {
    final payload =
        await (widget.scanQr?.call(context) ?? _scanPayload(context));
    if (!context.mounted) {
      return;
    }
    final plate = payload == null ? null : plateFromQrPayload(payload);
    if (plate == null) {
      if (payload != null) {
        showInfoSnack(context, context.l10n.checkOutQrUnreadable);
      }
      return;
    }
    await _resolveAndOpen(context, plate);
  }

  Future<String?> _scanPayload(BuildContext context) async {
    if (!kIsWeb) {
      return scanQrWithCamera(context);
    }
    final capture = widget.capture;
    final decoder = widget.qrDecoder;
    if (capture == null || decoder == null) {
      return null;
    }
    try {
      final file = await capture.capture();
      if (file == null) {
        return null;
      }
      return await decoder.decode(await file.readAsBytes());
    } catch (_) {
      return null;
    }
  }

  /// Resolves a scanned or typed plate on the server and opens its payment
  /// dialog when exactly one open session matches (USB QR readers type the
  /// plate and send Enter).
  /// A second scan (or Enter) while one is resolving or charging is ignored.
  Future<void> _resolveAndOpen(BuildContext context, String rawPlate) async {
    final plate = rawPlate.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (plate.isEmpty || _inFlow) {
      return;
    }
    _inFlow = true;
    final OpenSession? session;
    try {
      _searchController.text = plate;
      final cubit = context.read<CheckOutCubit>()..search(plate);
      session = await cubit.resolvePlate(plate);
    } finally {
      _inFlow = false;
    }
    if (!context.mounted) {
      return;
    }
    if (session == null) {
      showInfoSnack(context, context.l10n.checkOutQrNoSession(plate));
      return;
    }
    await _startCheckout(context, session, _plateOf(context, session));
  }

  Future<void> _issueAndShowReceipt(
    BuildContext context,
    CheckOutReceipt receipt,
  ) async {
    await _attachExitEvidence(context, receipt);
    final fiscal = await _issueFiscal(receipt);
    if (!context.mounted) {
      return;
    }
    await _showReceipt(context, receipt, fiscal: fiscal);
  }

  Future<void> _attachExitEvidence(
    BuildContext context,
    CheckOutReceipt receipt,
  ) async {
    final photos = _pendingExitPhotos;
    final clientRef = _exitClientRef;
    _pendingExitPhotos = const [];
    _exitClientRef = null;
    if (photos.isEmpty) {
      return;
    }
    if (receipt.pendingSync) {
      if (context.mounted)
        showInfoSnack(context, context.l10n.damageExitSkippedOffline);
      return;
    }
    if (!serviceLocator.isRegistered<AttachExitEvidence>()) {
      return;
    }
    final count = await serviceLocator<AttachExitEvidence>()(
      sessionId: receipt.id,
      photos: photos,
      clientRef: clientRef ?? DateTime.now().microsecondsSinceEpoch.toString(),
    );
    if (!context.mounted) {
      return;
    }
    if (count == null) {
      showErrorSnack(context, context.l10n.damageExitFailed);
    } else {
      showInfoSnack(context, context.l10n.damageExitSaved);
    }
  }

  /// Best effort: a fiscal failure never delays or breaks the receipt.
  Future<FiscalDocSummary?> _issueFiscal(CheckOutReceipt receipt) async {
    final customer = _pendingFiscalCustomer;
    _pendingFiscalCustomer = null;
    final config = _fiscalConfig;
    if (config == null ||
        !config.enabled ||
        !serviceLocator.isRegistered<IssueFiscalDocument>()) {
      return null;
    }
    return serviceLocator<IssueFiscalDocument>().forSession(
      receipt.id,
      config: config,
      customer: customer,
      online: _online(context),
    );
  }

  bool _online(BuildContext context) {
    try {
      return context.read<ConnectivityCubit>().state;
    } on ProviderNotFoundException {
      return true;
    }
  }

  Future<FiscalConfig?> _fiscalConfigFor() async {
    if (!serviceLocator.isRegistered<InvoicingRepository>()) {
      return null;
    }
    try {
      final config = await serviceLocator<InvoicingRepository>().config();
      return config.enabled ? config : null;
    } on Failure {
      return null;
    }
  }

  Future<void> _showReceipt(
    BuildContext context,
    CheckOutReceipt receipt, {
    FiscalDocSummary? fiscal,
  }) async {
    await _loadLoyalty(receipt.plate);
    if (!context.mounted) {
      return;
    }
    final evidenceUrl = receipt.pendingSync
        ? null
        : await receiptEvidenceUrl(receipt.id);
    if (!context.mounted) {
      return;
    }
    final feedbackUrl = receipt.pendingSync
        ? null
        : await receiptFeedbackUrl(receipt.id, plate: receipt.plate);
    if (!context.mounted) {
      return;
    }
    final data = _receiptData(
      receipt,
      evidenceUrl,
      feedbackUrl: feedbackUrl,
      fiscal: fiscal,
    );
    return showReceiptSummary(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(context, data),
      nextActionLabel: context.l10n.receiptNewCharge,
      onNextAction: () {
        // Back to a clean list with the cursor ready for the next plate.
        if (!resetActiveSearchField()) {
          context.read<CheckOutCubit>().search('');
        }
      },
    );
  }

  /// Refreshes the plate progress so the receipt can print it.
  Future<void> _loadLoyalty(String plate) async {
    if (!serviceLocator.isRegistered<LoyaltyStatusCubit>()) {
      return;
    }
    try {
      await context.read<LoyaltyStatusCubit>().load(plate);
    } on ProviderNotFoundException {
      // No loyalty provider on this route.
    }
  }

  LoyaltyStatus? get _loyaltyStatus {
    if (!serviceLocator.isRegistered<LoyaltyStatusCubit>()) {
      return null;
    }
    try {
      final state = context.read<LoyaltyStatusCubit>().state;
      return state is LoyaltyStatusReady ? state.status : null;
    } on ProviderNotFoundException {
      return null;
    }
  }

  static String? _pricingLabel(FarePricing? pricing) {
    if (pricing == null) {
      return null;
    }
    final percent = (pricing.multiplierBps / 100).toStringAsFixed(
      pricing.multiplierBps % 100 == 0 ? 0 : 2,
    );
    return '${pricing.ruleName} x$percent';
  }

  ReceiptData _receiptData(
    CheckOutReceipt receipt,
    String? evidenceUrl, {
    String? feedbackUrl,
    FiscalDocSummary? fiscal,
  }) => ReceiptData(
    kind: ReceiptKind.checkOut,
    plate: receipt.plate,
    entryTime: receipt.entryTime,
    exitTime: receipt.exitTime,
    amountCharged: receipt.amountCharged,
    ticketNumber: receipt.ticketNumber,
    paymentMethod: receipt.paymentMethod,
    cardType: receipt.cardType,
    cashReceived: receipt.cashReceived,
    cashChange: receipt.cashChange,
    discountAmount: receipt.discountAmount,
    discountReason: receipt.discountReason,
    pendingSync: receipt.pendingSync,
    onlinePaidAmount: receipt.onlinePaidAmount,
    grossAmount: receipt.grossAmount,
    adjustments: receipt.adjustments,
    pricingLabel: _pricingLabel(receipt.pricing),
    pricingDelta: receipt.pricing?.delta ?? 0,
    loyaltyVisits: _loyaltyStatus?.visits,
    loyaltyRequired: _loyaltyStatus?.required,
    fiscalNumber: fiscal?.fullNumber,
    fiscalType: fiscal == null
        ? null
        : (fiscal.docType == FiscalDocType.invoice ? 'invoice' : 'pos'),
    cufe: fiscal?.status.isAccepted ?? false ? fiscal?.cufe : null,
    fiscalQr: fiscal?.status.isAccepted ?? false ? fiscal?.qrData : null,
    fiscalPending: fiscal != null && !fiscal.status.isAccepted,
    evidenceUrl: evidenceUrl,
    feedbackUrl: receipt.pendingSync ? null : feedbackUrl,
  );
}

/// Plate shown for a session; the view always carries it, the fallback only
/// covers rows synced before the plate column existed.
String _plateOf(BuildContext context, OpenSession session) =>
    session.plate.isEmpty
    ? context.l10n.unknownVehicle(session.vehicleId)
    : session.plate;

/// Rebuilds only when what it renders changes (not on submission status).
class _SessionsList extends StatelessWidget {
  const _SessionsList({
    required this.rememberedMethod,
    required this.onMethodChosen,
    required this.onCheckOut,
    required this.canReprint,
    this.openingSessionId,
    this.evidenceRepository,
  });

  final PaymentMethod? rememberedMethod;
  final ValueChanged<PaymentMethod> onMethodChosen;
  final bool canReprint;
  final SessionEvidenceRepository? evidenceRepository;
  final int? openingSessionId;
  final Future<void> Function(
    BuildContext context,
    OpenSession session,
    String plate,
  )
  onCheckOut;

  static const _loadMoreThreshold = 200.0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CheckOutCubit, CheckOutState>(
      buildWhen: (previous, current) =>
          previous is! CheckOutLoaded ||
          current is! CheckOutLoaded ||
          previous.visible != current.visible ||
          previous.hasMore != current.hasMore ||
          previous.loadingMore != current.loadingMore,
      builder: (context, state) => switch (state) {
        CheckOutInitial() || CheckOutLoading() => const SkeletonList(),
        CheckOutFailure(:final message, :final failure) => ErrorState(
          message: context.l10n.errorText(message, failure),
          onRetry: () =>
              unawaited(context.read<CheckOutCubit>().loadOpenSessions()),
        ),
        final CheckOutLoaded loaded => _buildList(context, loaded),
      },
    );
  }

  Widget _buildList(BuildContext context, CheckOutLoaded state) {
    if (state.visible.isEmpty) {
      final query = state.query;
      return EmptyState(
        title: query.isEmpty ? context.l10n.checkOutEmptyTitle : null,
        message: query.isEmpty
            ? context.l10n.checkOutEmptyHint
            : context.l10n.checkOutNoMatch(query),
        icon: query.isEmpty ? Icons.local_parking_outlined : Icons.search_off,
        action: query.isEmpty
            ? FilledButton.tonalIcon(
                onPressed: () => context.go('/check-in'),
                icon: const Icon(Icons.login),
                label: Text(context.l10n.checkOutGoToCheckIn),
              )
            : TextButton.icon(
                onPressed: () {
                  context.read<CheckOutCubit>().search('');
                  resetActiveSearchField();
                },
                icon: const Icon(Icons.clear),
                label: Text(context.l10n.checkOutClearSearch),
              ),
      );
    }
    final showFooter = state.hasMore;
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (showFooter &&
            notification.metrics.extentAfter < _loadMoreThreshold) {
          unawaited(context.read<CheckOutCubit>().loadMore());
        }
        return false;
      },
      child: ListView.builder(
        itemCount: state.visible.length + (showFooter ? 1 : 0),
        itemBuilder: (context, index) => index == state.visible.length
            ? _LoadMoreTile(loading: state.loadingMore)
            : _tileFor(context, state.visible[index]),
      ),
    );
  }

  Widget _tileFor(BuildContext context, OpenSession session) {
    final plate = _plateOf(context, session);
    return _SessionTile(
      session: session,
      plate: plate,
      canReprint: canReprint,
      busy: session.id == openingSessionId,
      evidenceRepository: evidenceRepository,
      onCharge: () => onCheckOut(context, session, plate),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.plate,
    required this.onCharge,
    required this.canReprint,
    this.busy = false,
    this.evidenceRepository,
  });

  final OpenSession session;
  final String plate;
  final VoidCallback onCharge;
  final bool canReprint;
  final SessionEvidenceRepository? evidenceRepository;

  /// Its charge flow is running: the button shows progress and is disabled.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final longStay = isLongStay(session.entryTime);
    return Card(
      margin: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.md, Space.xs),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        isThreeLine: true,
        // The whole row charges: a gloved tap anywhere on it opens the flow.
        onTap: busy ? null : onCharge,
        // Phones keep the full width for the plate, chips and actions.
        leading: MediaQuery.sizeOf(context).width < 600
            ? null
            : CircleAvatar(
                backgroundColor: longStay
                    ? scheme.tertiaryContainer
                    : scheme.primaryContainer,
                child: Icon(
                  longStay
                      ? Icons.timer_outlined
                      : Icons.directions_car_outlined,
                  size: 20,
                  color: longStay
                      ? scheme.onTertiaryContainer
                      : scheme.onPrimaryContainer,
                ),
              ),
        title: Text(plate),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.sessionEntry(Formatters.dateTime(session.entryTime))),
            const SizedBox(height: 2),
            // Wrap so the elapsed time and chips never overflow when the
            // trailing actions (Cobrar + reprint) narrow the row on phones.
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        elapsedLabel(l10n, session.entryTime),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (longStay)
                  StatusChip(
                    label: l10n.checkOutLongStay,
                    tone: StatusTone.warning,
                    icon: Icons.warning_amber_outlined,
                  ),
                if (session.hasPass)
                  StatusChip(
                    label: l10n.paymentMonthlyPass,
                    tone: StatusTone.success,
                    icon: Icons.card_membership,
                  ),
                if (session.onlinePaidAmount > 0)
                  StatusChip(
                    label: l10n.checkOutPaidOnline,
                    tone: StatusTone.success,
                    icon: Icons.qr_code_2_outlined,
                  ),
                if (session.leftKeys)
                  StatusChip(
                    label: l10n.checkInLeftKeysShort,
                    tone: StatusTone.neutral,
                    icon: Icons.key_outlined,
                  ),
                if (session.photoCount > 0)
                  ActionChip(
                    avatar: const Icon(Icons.photo_library_outlined, size: 16),
                    label: Text(l10n.sessionEvidenceShort(session.photoCount)),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showSessionEvidence(
                      context,
                      sessionId: session.id,
                      plate: plate,
                      repository: evidenceRepository,
                    ),
                  ),
              ],
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canReprint)
              AppIconButton(
                tooltip: l10n.checkOutReprintTicket,
                icon: Icons.receipt_long_outlined,
                onPressed: () => _reprintTicket(context),
              ),
            _buildChargeButton(context),
          ],
        ),
      ),
    );
  }

  Widget _buildChargeButton(BuildContext context) => FilledButton(
    key: ValueKey('check_out_charge_${session.id}'),
    onPressed: busy ? null : onCharge,
    child: busy
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(context.l10n.checkOutCharge),
  );

  /// Reprints the entry ticket (with its exit QR) for a car still inside.
  Future<void> _reprintTicket(BuildContext context) async {
    final evidenceUrl = await receiptEvidenceUrl(session.id);
    if (!context.mounted) {
      return;
    }
    final data = ReceiptData(
      kind: ReceiptKind.checkIn,
      plate: plate,
      entryTime: session.entryTime,
      photoCount: session.photoCount,
      evidenceUrl: evidenceUrl,
    );
    return showReceipt(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(context, data),
    );
  }
}

class _LoadMoreTile extends StatelessWidget {
  const _LoadMoreTile({required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: loading
            ? const CircularProgressIndicator()
            : OutlinedButton(
                onPressed: () => context.read<CheckOutCubit>().loadMore(),
                child: Text(context.l10n.actionLoadMore),
              ),
      ),
    );
  }
}

class _ShiftBanner extends StatelessWidget {
  const _ShiftBanner();

  @override
  Widget build(BuildContext context) {
    final ShiftCubit cubit;
    try {
      cubit = context.watch<ShiftCubit>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    if (cubit.state.status != ShiftStatus.loaded ||
        cubit.state.current != null) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_outlined, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.checkOutNoShift,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          TextButton(
            onPressed: () => context.go('/shift'),
            child: Text(context.l10n.shiftOpen),
          ),
        ],
      ),
    );
  }
}

/// The method preselected before a pass is detected. A remembered monthly
/// pass is meaningless without an active pass, so it falls back to cash.
PaymentMethod _basePaymentMethod(PaymentMethod? remembered) =>
    remembered == null || remembered == PaymentMethod.monthlyPass
    ? PaymentMethod.cash
    : remembered;
