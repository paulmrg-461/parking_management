import 'dart:async';

import 'package:cross_file/cross_file.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/realtime/local_activity.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/attempt_key.dart';
import '../../../core/qr/qr_decoder.dart';
import '../../../core/qr/qr_scan_page.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/filter_bar.dart';
import '../../evidence/presentation/receipt_evidence_url.dart';
import '../../feedback/presentation/receipt_feedback_url.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/plate_keypad.dart';
import '../../../core/widgets/search_field.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/sync_badge.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../../core/network/connectivity_cubit.dart';
import '../../evidence/application/evidence_link_resolver.dart';
import '../../feedback/application/feedback_link_resolver.dart';
import '../../invoicing/application/fiscal_config_loader.dart';
import '../../invoicing/application/issue_fiscal_document.dart';
import '../../damage_comparison/application/attach_exit_evidence.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../loyalty/application/loyalty_status_cubit.dart';
import '../../loyalty/domain/entities/loyalty_status.dart';
import '../../plate_scanning/domain/ports/plate_image_capture.dart';
import '../../home/application/dashboard_cubit.dart';
import '../../shifts/application/shift_cubit.dart';
import '../../receipt_printing/application/receipt_printing.dart';
import '../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../notifications/presentation/realtime_activity_listener.dart';
import '../application/check_out_cubit.dart';
import '../application/check_out_preferences.dart';
import '../application/desk_options_service.dart';
import '../domain/entities/check_out_receipt.dart';
import '../../../core/receipt/payment_method.dart';
import '../domain/entities/open_session.dart';
import 'desk_options.dart';
import 'payment_method_dialog.dart';
import 'receipt_data_mapper.dart';
import 'widgets/check_out_helpers.dart';
import 'widgets/evidence_launcher.dart';
import 'widgets/sessions_list.dart';
import 'widgets/shift_banner.dart';
import '../../lots/presentation/lot_role_context.dart';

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
    this.onOpenEvidence,
    this.deskOptions,
    this.preferences,
    this.attachExitEvidence,
    this.issueFiscalDocument,
    this.fiscalConfig,
    this.evidenceLinks,
    this.feedbackLinks,
    this.receiptPrinting,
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

  /// Opens a session's evidence; the route builder wires the implementation.
  final EvidenceLauncher? onOpenEvidence;

  /// Agreements + rewards for the settlement dialog. Optional.
  final DeskOptionsService? deskOptions;

  /// Last payment method memory. Optional.
  final CheckOutPreferences? preferences;

  /// Exit evidence uploader and fiscal issuance, wired by the router.
  final AttachExitEvidence? attachExitEvidence;
  final IssueFiscalDocument? issueFiscalDocument;
  final FiscalConfigLoader? fiscalConfig;

  /// Builds the receipt's token evidence link; injected by the router.
  final EvidenceLinkResolver? evidenceLinks;

  /// Builds the receipt's survey link; injected by the router.
  final FeedbackLinkResolver? feedbackLinks;

  /// Printing adapters injected by the router; null disables printing.
  final ReceiptPrinting? receiptPrinting;

  @override
  State<CheckOutPage> createState() => _CheckOutPageState();
}

class _CheckOutPageState extends State<CheckOutPage> {
  FiscalConfig? _fiscalConfig;
  FiscalCustomer? _pendingFiscalCustomer;
  List<XFile> _pendingExitPhotos = const [];

  /// Upload reference of the exit photos: stable while the same session is
  /// retried, never lent to another one.
  final _exitRef = AttemptKey();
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
    final method = widget.preferences?.readLastMethod();
    if (method != null) {
      setState(() => _rememberedMethod = method);
    }
  }

  void _chooseMethod(PaymentMethod method) {
    // Persisted only once the server confirms the check-out.
    _pendingMethod = method;
  }

  Future<void> _rememberMethod(PaymentMethod method) async {
    await widget.preferences?.writeLastMethod(method);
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
            _buildFilterBar(context),
            const ShiftBanner(),
            Expanded(
              child: SessionsList(
                rememberedMethod: _rememberedMethod,
                onMethodChosen: _chooseMethod,
                onCheckOut: _startCheckout,
                canReprint: _canDiscount(context),
                openingSessionId: _openingSessionId,
                onOpenEvidence: widget.onOpenEvidence,
                evidenceLinks: widget.evidenceLinks,
                receiptPrinting: widget.receiptPrinting,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: FilterBar(
        summary: switch (context.watch<CheckOutCubit>().state) {
          CheckOutLoaded(:final total, :final sessions) =>
            context.l10n.parkedCount(total ?? sessions.length),
          _ => null,
        },
        children: [
          // Shrinks on phones (a fixed width overflowed at 360 dp).
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _searchMaxWidth),
            child: Row(
              children: [
                Expanded(child: _buildSearchField(context)),
                if (_canScanQr) ...[
                  const SizedBox(width: Space.sm),
                  AppIconButton(
                    variant: AppIconButtonVariant.filledTonal,
                    tooltip: context.l10n.checkOutScanQr,
                    onPressed: () => unawaited(_scanQr(context)),
                    icon: Icons.qr_code_scanner,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _searchMaxWidth = 360.0;

  bool get _canScanQr =>
      !kIsWeb || (widget.capture != null && widget.qrDecoder != null);

  /// Enter resolves the typed plate and opens its payment dialog directly.
  Widget _buildSearchField(BuildContext context) {
    final cubit = context.read<CheckOutCubit>();
    return SearchField(
      label: context.l10n.searchPlate,
      controller: _searchController,
      onChanged: cubit.search,
      onSubmitted: (value) => unawaited(_resolveAndOpen(context, value)),
      onKeypad: () => showPlateKeypad(
        context,
        controller: _searchController,
        onChanged: (value) {
          cubit.search(value);
          if (mounted) {
            setState(() {});
          }
        },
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
        _announce(context, result);
        unawaited(context.read<DashboardCubit>().load());
        _refreshShift(context);
        unawaited(_issueAndShowReceipt(context, result));
      case SubmissionFailed(:final message, :final failure):
        showErrorSnack(context, context.l10n.errorText(message, failure));
      default:
        break;
    }
  }

  /// Queued charges say so (not "done"): the server does not have them yet.
  void _announce(BuildContext context, CheckOutReceipt result) {
    final l10n = context.l10n;
    final message = result.pendingSync
        ? l10n.checkOutQueued(result.plate)
        : '${l10n.receiptDoneTitle}: ${result.plate}';
    unawaited(SemanticsService.announce(message, Directionality.of(context)));
    if (result.pendingSync) {
      showInfoSnack(context, message);
    }
  }

  void _refreshShift(BuildContext context) {
    try {
      unawaited(context.read<ShiftCubit>().load());
    } on ProviderNotFoundException {
      // Isolated tests may not provide the shell-level shift cubit.
    }
  }

  /// Discounts need an admin of the checkout's (active) lot.
  bool _canDiscount(BuildContext context) => context.readLotAdmin();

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
    final merchants = await merchantDeskOptions(
      context,
      session.id,
      desk: widget.deskOptions,
    );
    if (!context.mounted) {
      _setOpening(null);
      return;
    }
    final loyalty = loyaltyDeskOptions(
      context,
      session.id,
      preview,
      desk: widget.deskOptions,
    );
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
          : basePaymentMethod(_rememberedMethod),
    );
    if (choice == null) {
      return;
    }
    _pendingFiscalCustomer = choice.fiscalCustomer;
    _pendingExitPhotos = choice.exitPhotos;
    if (_pendingExitPhotos.isNotEmpty) {
      _exitRef.keyFor('${session.id}');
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
    await _startCheckout(context, session, plateOfSession(context, session));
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
    final clientRef = _exitRef.keyFor('${receipt.id}');
    _pendingExitPhotos = const [];
    _exitRef.clear();
    if (photos.isEmpty) {
      return;
    }
    if (receipt.pendingSync) {
      if (context.mounted) {
        showInfoSnack(context, context.l10n.damageExitSkippedOffline);
      }
      return;
    }
    final attach = widget.attachExitEvidence;
    if (attach == null) {
      return;
    }
    final count = await attach(
      sessionId: receipt.id,
      photos: photos,
      clientRef: clientRef,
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
    final issue = widget.issueFiscalDocument;
    if (config == null || !config.enabled || issue == null) {
      return null;
    }
    return issue.forSession(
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
    return widget.fiscalConfig?.load();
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
        : await receiptEvidenceUrl(receipt.id, resolver: widget.evidenceLinks);
    if (!context.mounted) {
      return;
    }
    final feedbackUrl = receipt.pendingSync
        ? null
        : await receiptFeedbackUrl(
            receipt.id,
            plate: receipt.plate,
            resolver: widget.feedbackLinks,
          );
    if (!context.mounted) {
      return;
    }
    final data = checkOutReceiptData(
      receipt,
      evidenceUrl,
      feedbackUrl: feedbackUrl,
      fiscal: fiscal,
      loyalty: _loyaltyStatus,
    );
    return showReceiptSummary(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(
        context,
        data,
        printing: widget.receiptPrinting,
      ),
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
    try {
      await context.read<LoyaltyStatusCubit>().load(plate);
    } on ProviderNotFoundException {
      // No loyalty provider on this route.
    }
  }

  LoyaltyStatus? get _loyaltyStatus {
    try {
      final state = context.read<LoyaltyStatusCubit>().state;
      return state is LoyaltyStatusReady ? state.status : null;
    } on ProviderNotFoundException {
      return null;
    }
  }
}
