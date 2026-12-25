import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/realtime/local_activity.dart';
import '../../../core/state/submission.dart';
import '../../../core/qr/qr_decoder.dart';
import '../../../core/qr/qr_scan_page.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/filter_bar.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/plate_keypad.dart';
import '../../../core/widgets/search_field.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/sync_badge.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../evidence/application/evidence_link_resolver.dart';
import '../../plate_scanning/domain/ports/plate_image_capture.dart';
import '../../home/application/dashboard_cubit.dart';
import '../../shifts/application/shift_cubit.dart';
import '../../invoicing/presentation/fiscal_notice_controller.dart';
import '../../invoicing/presentation/widgets/fiscal_notice.dart';
import '../../receipt_printing/application/receipt_printing.dart';
import '../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../notifications/presentation/realtime_activity_listener.dart';
import '../application/check_out_cubit.dart';
import '../application/check_out_flow_cubit.dart';
import '../application/check_out_follow_up.dart';
import '../application/lost_receipts_cubit.dart';
import '../domain/entities/check_out_receipt.dart';
import 'desk_options.dart';
import 'payment_method_dialog.dart';
import 'receipt_data_mapper.dart';
import 'widgets/check_out_helpers.dart';
import 'widgets/evidence_launcher.dart';
import 'widgets/lost_receipt_banner.dart';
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
    this.evidenceLinks,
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

  /// Token evidence link of the entry-ticket reprint; injected by the router.
  final EvidenceLinkResolver? evidenceLinks;

  /// Printing adapters injected by the router; null disables printing.
  final ReceiptPrinting? receiptPrinting;

  @override
  State<CheckOutPage> createState() => _CheckOutPageState();
}

class _CheckOutPageState extends State<CheckOutPage> {
  final _searchController = TextEditingController();
  late final _lostReceipts = LostReceiptsCubit(
    context.read<CheckOutFlowCubit>(),
  );

  @override
  void initState() {
    super.initState();
    unawaited(_lostReceipts.load());
    unawaited(context.read<CheckOutCubit>().loadOpenSessions());
    final query = widget.initialQuery?.trim();
    if (query != null && query.isNotEmpty) {
      _searchController.text = query;
      context.read<CheckOutCubit>().search(query);
    }
    final scan = widget.scanPlate?.trim();
    if (scan != null && scan.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _resolveAndOpen(scan);
        }
      });
    }
  }

  @override
  void dispose() {
    unawaited(_lostReceipts.close());
    _searchController.dispose();
    super.dispose();
  }

  /// Another device checked a car in/out: the list must not stay stale.
  void _refreshFromActivity() {
    unawaited(_lostReceipts.load());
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
      body: MultiBlocListener(
        listeners: [
          BlocListener<CheckOutCubit, CheckOutState>(
            listenWhen: _submissionSettled,
            listener: _onSubmission,
          ),
          BlocListener<CheckOutFlowCubit, CheckOutFlowState>(
            // A refreshed preview belongs to the dialog that is already open.
            listenWhen: (previous, current) =>
                previous is! CheckOutFlowReady || current is! CheckOutFlowReady,
            listener: _onFlow,
          ),
        ],
        child: _headerScrolls(context)
            ? NestedScrollView(
                headerSliverBuilder: (context, _) => [
                  SliverToBoxAdapter(child: _buildHeader(context)),
                ],
                body: _buildSessions(context),
              )
            : Column(
                children: [
                  _buildHeader(context),
                  Expanded(child: _buildSessions(context)),
                ],
              ),
      ),
    );
  }

  static const _largeText = 1.3;
  static const _lowScreen = 800.0;

  /// With large text on a phone the header alone fills the page and leaves no
  /// room for the list. Otherwise the search bar stays at hand.
  static bool _headerScrolls(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1) > _largeText &&
      MediaQuery.sizeOf(context).height < _lowScreen;

  Widget _buildHeader(BuildContext context) => Column(
    children: [
      _buildFilterBar(context),
      const ShiftBanner(),
      BlocProvider.value(
        value: _lostReceipts,
        child: const LostReceiptBanner(),
      ),
    ],
  );

  Widget _buildSessions(BuildContext context) =>
      BlocSelector<CheckOutFlowCubit, CheckOutFlowState, int?>(
        selector: (state) => state.openingSessionId,
        builder: (context, openingSessionId) => SessionsList(
          onCheckOut: (session) =>
              unawaited(context.read<CheckOutFlowCubit>().open(session)),
          canReprint: _canDiscount(context),
          openingSessionId: openingSessionId,
          onOpenEvidence: widget.onOpenEvidence,
          evidenceLinks: widget.evidenceLinks,
          receiptPrinting: widget.receiptPrinting,
        ),
      );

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
      onSubmitted: _resolveAndOpen,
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

  static bool _submissionSettled(
    CheckOutState previous,
    CheckOutState current,
  ) =>
      submissionJustFailed(previous.submission, current.submission) ||
      submissionJustSucceeded(previous.submission, current.submission);

  void _onSubmission(BuildContext context, CheckOutState state) {
    switch (state.submission) {
      case SubmissionSucceeded<CheckOutReceipt>(:final result):
        LocalActivity.remember('check_out', result.id);
        _announce(context, result);
        unawaited(context.read<DashboardCubit>().load());
        _refreshShift(context);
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

  /// A rejected charge is already reported by [_onSubmission].
  void _onFlow(BuildContext context, CheckOutFlowState state) {
    unawaited(_lostReceipts.load());
    switch (state) {
      case CheckOutFlowReady():
        unawaited(_askPayment(context, state));
      case CheckOutFlowNotFound(:final plate):
        showInfoSnack(context, context.l10n.checkOutQrNoSession(plate));
      case CheckOutFlowDone(:final outcome):
        _reportExitPhotos(context, outcome.exitPhotos);
        unawaited(_showReceipt(context, outcome));
      default:
        break;
    }
  }

  Future<void> _askPayment(
    BuildContext context,
    CheckOutFlowReady ready,
  ) async {
    final flow = context.read<CheckOutFlowCubit>();
    final choice = await showCheckoutDialog(
      context,
      plate: plateOfSession(context, ready.session),
      canDiscount: _canDiscount(context),
      preview: ready.preview,
      merchants: merchantDeskOptions(flow, ready),
      loyalty: loyaltyDeskOptions(flow, ready),
      fiscal: ready.fiscal,
      online: ready.online,
      exitPhotosEnabled: ready.online,
      capture: widget.capture,
      initialMethod: ready.initialMethod,
      adminOnly: ready.adminOnly,
    );
    if (choice == null) {
      flow.cancel();
    } else {
      unawaited(flow.pay(choice));
    }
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
    _resolveAndOpen(plate);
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
  void _resolveAndOpen(String rawPlate) {
    final plate = rawPlate.replaceAll(RegExp(r'\s'), '').toUpperCase();
    final flow = context.read<CheckOutFlowCubit>();
    if (plate.isEmpty || flow.state.isBusy) {
      return;
    }
    _searchController.text = plate;
    context.read<CheckOutCubit>().search(plate);
    unawaited(flow.openPlate(plate));
  }

  void _reportExitPhotos(BuildContext context, ExitPhotosOutcome photos) {
    final l10n = context.l10n;
    switch (photos) {
      case ExitPhotosOutcome.none:
        break;
      case ExitPhotosOutcome.saved:
        showInfoSnack(context, l10n.damageExitSaved);
      case ExitPhotosOutcome.failed:
        showErrorSnack(context, l10n.damageExitFailed);
      case ExitPhotosOutcome.skippedOffline:
        showInfoSnack(context, l10n.damageExitSkippedOffline);
    }
  }

  Future<void> _showReceipt(BuildContext context, CheckOutOutcome outcome) =>
      _showSummary(
        context,
        outcome,
        FiscalNoticeController(
          outcome.fiscal,
          send: context.read<CheckOutFlowCubit>().retryFiscal,
        ),
      );

  Future<void> _showSummary(
    BuildContext context,
    CheckOutOutcome outcome,
    FiscalNoticeController fiscal,
  ) {
    final live = _liveReceipt(outcome, fiscal);
    return showReceiptSummary(
      context,
      live.data(),
      live: live,
      onPrint: () async {
        await showReceiptPrintSheet(
          context,
          live.data(),
          printing: widget.receiptPrinting,
        );
        // Printing closed the receipt, and with it a notice still to solve.
        if (context.mounted && fiscal.outcome.needsAttention) {
          await _showSummary(context, outcome, fiscal);
        }
      },
      nextActionLabel: context.l10n.receiptNewCharge,
      onNextAction: () {
        // Back to a clean list with the cursor ready for the next plate.
        if (!resetActiveSearchField()) {
          context.read<CheckOutCubit>().search('');
        }
      },
    );
  }

  /// The receipt with the document of a retry as soon as it is issued.
  LiveReceipt _liveReceipt(
    CheckOutOutcome outcome,
    FiscalNoticeController fiscal,
  ) => LiveReceipt(
    changes: fiscal,
    data: () => checkOutReceiptData(
      outcome.receipt,
      outcome.evidenceUrl,
      feedbackUrl: outcome.feedbackUrl,
      fiscal: fiscal.outcome.document,
      loyalty: outcome.loyalty,
    ),
    notice: () => fiscal.visible ? FiscalNotice(controller: fiscal) : null,
  );
}
