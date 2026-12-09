import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/error/failure.dart';
import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/receipt/payment_method.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/whatsapp_launcher.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../app/di/injection.dart';
import '../../feedback/presentation/receipt_feedback_url.dart';
import '../../invoicing/domain/entities/fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_resolution.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../invoicing/domain/repositories/invoicing_repository.dart';
import '../../invoicing/presentation/widgets/fiscal_customer_form.dart';
import '../../auth/application/auth_cubit.dart';
import '../../customer_messages/domain/repositories/customer_message_repository.dart';
import '../../settings/application/whatsapp_mode.dart';
import '../../settings/domain/whatsapp_url.dart';
import '../../../core/widgets/money_text.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/metric_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/status_chip.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../evidence/domain/repositories/session_evidence_repository.dart';
import '../../evidence/presentation/session_evidence_sheet.dart';
import '../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../application/vehicle_history_cubit.dart';
import '../domain/entities/vehicle_history.dart';
import 'customer_message.dart';

class VehicleHistoryPage extends StatefulWidget {
  const VehicleHistoryPage({
    super.key,
    this.initialPlate,
    this.onCharge,
    this.onCheckIn,
    this.evidenceRepository,
  });

  /// Opens check-out filtered by the plate. Injectable so a widget test can
  /// record it without a router.
  final void Function(BuildContext context, String plate)? onCharge;

  /// Opens check-in for a vehicle that is not inside. Injectable for tests.
  final void Function(BuildContext context, String plate)? onCheckIn;

  /// Injectable for widget tests; production resolves it from the locator.
  final SessionEvidenceRepository? evidenceRepository;

  final String? initialPlate;

  @override
  State<VehicleHistoryPage> createState() => _VehicleHistoryPageState();
}

class _VehicleHistoryPageState extends State<VehicleHistoryPage> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    final plate = widget.initialPlate?.trim();
    if (plate != null && plate.isNotEmpty) {
      _controller.text = plate;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<VehicleHistoryCubit>().search(plate);
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    final plate = _controller.text.trim();
    if (plate.isNotEmpty) {
      context.read<VehicleHistoryCubit>().search(plate);
    }
  }

  /// Vehicles are global: blocking one blocks it in every lot, so only a
  /// platform admin may (the server enforces it too, 0158).
  bool _canBlacklist(BuildContext context) {
    try {
      return switch (context.read<AuthCubit>().state) {
        AuthAuthenticated(:final session) => session.user.isPlatformAdmin,
        _ => false,
      };
    } on ProviderNotFoundException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.vehicleHistoryTitle),
        actions: const [EmergencyAction()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.md),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: l10n.plateLabel,
                hintText: l10n.plateHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: l10n.actionConfirm,
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _search,
                ),
              ),
            ),
          ),
          Expanded(
            child: BlocListener<VehicleHistoryCubit, VehicleHistoryState>(
              listenWhen: (previous, current) =>
                  previous.failure != current.failure &&
                  current.failure != null,
              listener: (context, state) {
                final failure = state.failure!;
                showErrorSnack(context, context.l10n.failure(failure));
                context.read<VehicleHistoryCubit>().clearFailure();
              },
              child: BlocBuilder<VehicleHistoryCubit, VehicleHistoryState>(
                builder: (context, state) => switch (state.status) {
                  VehicleHistoryStatus.initial => _Hint(
                    message: l10n.vehicleHistoryPrompt,
                  ),
                  VehicleHistoryStatus.loading => const SkeletonList(),
                  VehicleHistoryStatus.failure => ErrorState(
                    message: state.failure == null
                        ? l10n.errorUnknown
                        : l10n.failure(state.failure!),
                    onRetry: _search,
                  ),
                  VehicleHistoryStatus.loaded => _HistoryBody(
                    key: ValueKey(state.history!.plate),
                    history: state.history!,
                    canBlacklist: _canBlacklist(context),
                    onCharge: widget.onCharge ?? _chargeInCheckOut,
                    onCheckIn: widget.onCheckIn ?? _checkInWithPlate,
                    evidenceRepository: widget.evidenceRepository,
                  ),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.history,
            size: Space.xxl,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: Space.md),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg),
            child: Text(message, textAlign: TextAlign.center),
          ),
        ],
      ),
    );
  }
}

void _chargeInCheckOut(BuildContext context, String plate) =>
    context.push('/check-out?plate=${Uri.encodeQueryComponent(plate)}');

void _checkInWithPlate(BuildContext context, String plate) =>
    context.push('/check-in?plate=${Uri.encodeQueryComponent(plate)}');

class _HistoryBody extends StatefulWidget {
  const _HistoryBody({
    super.key,
    required this.history,
    required this.canBlacklist,
    required this.onCharge,
    required this.onCheckIn,
    this.evidenceRepository,
  });

  final VehicleHistory history;
  final bool canBlacklist;
  final void Function(BuildContext context, String plate) onCharge;
  final void Function(BuildContext context, String plate) onCheckIn;
  final SessionEvidenceRepository? evidenceRepository;

  @override
  State<_HistoryBody> createState() => _HistoryBodyState();
}

class _HistoryBodyState extends State<_HistoryBody> {
  int? _lotFilter;

  VehicleHistory get history => widget.history;
  bool get canBlacklist => widget.canBlacklist;

  List<VehicleHistorySession> get _sessions => _lotFilter == null
      ? history.sessions
      : [
          for (final session in history.sessions)
            if (session.lotId == _lotFilter) session,
        ];

  Future<void> _editNotes(BuildContext context) async {
    final notes = await showDialog<String>(
      context: context,
      builder: (_) => _NotesDialog(initial: history.notes ?? ''),
    );
    if (notes != null && context.mounted) {
      await context.read<VehicleHistoryCubit>().updateFlags(notes: notes);
    }
  }

  Future<void> _editOwner(BuildContext context) async {
    final result = await showDialog<({String name, String phone})>(
      context: context,
      builder: (_) => _OwnerDialog(
        initialName: history.ownerName ?? '',
        initialPhone: history.ownerPhone ?? '',
      ),
    );
    if (result != null && context.mounted) {
      await context.read<VehicleHistoryCubit>().updateFlags(
        ownerName: result.name,
        ownerPhone: result.phone,
      );
    }
  }

  Future<void> _writeOnWhatsapp(BuildContext context) async {
    final phone = history.ownerPhone;
    if (phone == null) {
      return;
    }
    final url = whatsappUrl(
      phone,
      text: generalWhatsappMessage(l10n: context.l10n, plate: history.plate),
    );
    await openWhatsapp(context, url);
  }

  Future<void> _toggleBlacklist(BuildContext context) async {
    final l10n = context.l10n;
    final blocking = !history.isBlacklisted;
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: blocking ? l10n.vehicleBlacklistTitle : l10n.vehicleUnblockTitle,
        body: blocking
            ? l10n.vehicleBlacklistBody(history.plate)
            : l10n.vehicleUnblockBody(history.plate),
        confirmLabel: blocking ? l10n.vehicleBlacklist : l10n.vehicleUnblock,
        destructive: blocking,
      ),
    );
    if (confirmed && context.mounted) {
      await context.read<VehicleHistoryCubit>().updateFlags(
        blacklisted: blocking,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final details = [
      history.categoryName,
      if (history.color != null && history.color!.isNotEmpty) history.color!,
      if (history.brand != null && history.brand!.isNotEmpty) history.brand!,
    ].join(' · ');
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.lg),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(history.plate, style: textTheme.headlineSmall),
                    const Spacer(),
                    if (history.openSessions > 0)
                      StatusChip(
                        label: l10n.statusOpen,
                        tone: StatusTone.warning,
                      ),
                    if (history.isBlacklisted) ...[
                      const SizedBox(width: Space.xs),
                      StatusChip(
                        label: l10n.vehicleBlacklisted,
                        tone: StatusTone.warning,
                        icon: Icons.block,
                      ),
                    ],
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: Space.xs),
                  Text(details, style: textTheme.bodyMedium),
                ],
                if (history.ownerName != null &&
                    history.ownerName!.isNotEmpty) ...[
                  const SizedBox(height: Space.xs),
                  Row(
                    children: [
                      Icon(
                        Icons.person_outline,
                        size: 16,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: Space.xs),
                      Expanded(
                        child: Text(
                          '${l10n.vehicleOwner}: ${history.ownerName}',
                          style: textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: Space.md),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: MetricCard(
                          icon: Icons.directions_car_outlined,
                          label: l10n.vehicleHistoryVisits,
                          value: '${history.visits}',
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: MetricCard(
                          icon: Icons.payments_outlined,
                          label: l10n.vehicleHistoryTotalSpent,
                          value: Formatters.money(history.totalSpent),
                          tone: MetricTone.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (history.notes != null && history.notes!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: Space.sm),
            child: Card(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l10n.vehicleNotes, style: textTheme.labelMedium),
                    const SizedBox(height: Space.xs),
                    Text(history.notes!),
                  ],
                ),
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Wrap(
            spacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (history.ownerPhone != null)
                ActionChip(
                  avatar: const Icon(Icons.phone, size: 18),
                  label: Text(history.ownerPhone!),
                  onPressed: () => _writeOnWhatsapp(context),
                )
              else
                ActionChip(
                  avatar: Icon(
                    history.ownerName == null
                        ? Icons.person_add_alt_1_outlined
                        : Icons.add_ic_call_outlined,
                    size: 18,
                  ),
                  label: Text(
                    history.ownerName == null
                        ? l10n.vehicleAddOwner
                        : l10n.vehicleAddPhone,
                  ),
                  onPressed: () => _editOwner(context),
                ),
              if (history.ownerName != null || history.ownerPhone != null)
                IconButton(
                  tooltip: l10n.vehicleEditOwner,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => _editOwner(context),
                ),
              TextButton.icon(
                onPressed: () => _editNotes(context),
                icon: const Icon(Icons.notes_outlined),
                label: Text(
                  history.notes == null || history.notes!.isEmpty
                      ? l10n.vehicleAddNotes
                      : l10n.vehicleEditNotes,
                ),
              ),
              if (history.openSessions == 0)
                TextButton.icon(
                  onPressed: () => widget.onCheckIn(context, history.plate),
                  icon: const Icon(Icons.login),
                  label: Text(l10n.vehicleCheckInAction),
                ),
              if (canBlacklist)
                TextButton.icon(
                  onPressed: () => _toggleBlacklist(context),
                  icon: Icon(
                    history.isBlacklisted ? Icons.lock_open : Icons.block,
                  ),
                  label: Text(
                    history.isBlacklisted
                        ? l10n.vehicleUnblock
                        : l10n.vehicleBlacklist,
                  ),
                ),
            ],
          ),
        ),
        if (history.lots.length > 1 && history.currentLotVisits > 0) ...[
          const SizedBox(height: Space.sm),
          Text(
            l10n.vehicleHistoryCurrentLotVisits(history.currentLotVisits),
            style: textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: Space.lg),
        SectionHeader(
          icon: Icons.timeline,
          title: l10n.vehicleHistorySessions,
          action: history.lots.length <= 1
              ? null
              : DropdownButton<int?>(
                  value: _lotFilter,
                  underline: const SizedBox.shrink(),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(l10n.vehicleHistoryAllLots),
                    ),
                    for (final lot in history.lots)
                      DropdownMenuItem(value: lot.id, child: Text(lot.name)),
                  ],
                  onChanged: (value) => setState(() => _lotFilter = value),
                ),
        ),
        const SizedBox(height: Space.sm),
        if (history.sessions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Text(l10n.vehicleHistoryNoSessions),
          )
        else if (_sessions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.md),
            child: Text(l10n.vehicleHistoryNoSessions),
          )
        else
          for (var index = 0; index < _sessions.length; index++)
            _TimelineEntry(
              open: _sessions[index].status == 'open',
              last: index == _sessions.length - 1,
              child: _SessionTile(
                session: _sessions[index],
                plate: history.plate,
                phone: history.ownerPhone,
                onCharge: widget.onCharge,
                evidenceRepository: widget.evidenceRepository,
              ),
            ),
      ],
    );
  }
}

/// Movement timeline: a dot per session joined by a rail, so the visit history
/// reads chronologically instead of as a plain stack of cards.
class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.open,
    required this.last,
    required this.child,
  });

  final bool open;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                const SizedBox(height: Space.md),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: open ? scheme.tertiary : scheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({
    required this.session,
    required this.plate,
    required this.onCharge,
    this.phone,
    this.evidenceRepository,
  });

  final VehicleHistorySession session;
  final String plate;
  final void Function(BuildContext context, String plate) onCharge;
  final String? phone;
  final SessionEvidenceRepository? evidenceRepository;

  ReceiptData _receiptFor(FiscalDocSummary? fiscal, String? feedbackUrl) =>
      ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: plate,
        entryTime: session.entryTime,
        exitTime: session.exitTime,
        amountCharged: session.amountCharged,
        ticketNumber: session.ticketNumber,
        paymentMethod: session.paymentMethod,
        discountAmount: session.discountAmount,
        discountReason: session.discountReason,
        grossAmount: session.grossAmount,
        adjustments: session.adjustments,
        feedbackUrl: feedbackUrl,
        fiscalNumber: fiscal?.fullNumber,
        fiscalType: fiscal == null
            ? null
            : (fiscal.docType == FiscalDocType.invoice ? 'invoice' : 'pos'),
        cufe: fiscal?.status.isAccepted ?? false ? fiscal?.cufe : null,
        fiscalQr: fiscal?.status.isAccepted ?? false ? fiscal?.qrData : null,
        fiscalPending: fiscal != null && !fiscal.status.isAccepted,
      );

  Future<void> _sendWhatsapp(BuildContext context) async {
    if (whatsappAutoEnabled(context)) {
      await _queueReceipt(context);
      return;
    }
    final feedbackUrl = await receiptFeedbackUrl(session.id, plate: plate);
    if (!context.mounted) {
      return;
    }
    final url = whatsappUrl(
      phone!,
      text: receiptWhatsappMessage(
        l10n: context.l10n,
        plate: plate,
        session: session,
        feedbackUrl: feedbackUrl,
      ),
    );
    await openWhatsapp(context, url);
  }

  Future<void> _notifyReady(BuildContext context) async {
    if (whatsappAutoEnabled(context)) {
      await _queueReady(context);
      return;
    }
    final url = whatsappUrl(
      phone!,
      text: vehicleReadyWhatsappMessage(l10n: context.l10n, plate: plate),
    );
    await openWhatsapp(context, url);
  }

  Future<void> _queueReady(BuildContext context) async {
    final l10n = context.l10n;
    if (!serviceLocator.isRegistered<CustomerMessageRepository>()) {
      return;
    }
    try {
      await serviceLocator<CustomerMessageRepository>().enqueueWhatsapp(
        phone: phone!,
        template: 'vehicle_ready',
        params: [plate],
      );
      if (context.mounted) {
        showInfoSnack(context, l10n.whatsappQueued);
      }
    } on Failure catch (failure) {
      if (context.mounted) {
        showErrorSnack(context, l10n.failure(failure));
      }
    }
  }

  /// Automated path: the dispatcher sends it through the WhatsApp API.
  Future<void> _queueReceipt(BuildContext context) async {
    final l10n = context.l10n;
    if (!serviceLocator.isRegistered<CustomerMessageRepository>()) {
      return;
    }
    try {
      await serviceLocator<CustomerMessageRepository>().enqueueWhatsapp(
        phone: phone!,
        template: 'receipt',
        params: [
          plate,
          Formatters.money(session.amountCharged ?? 0),
          session.ticketNumber ?? '',
        ],
      );
      if (context.mounted) {
        showInfoSnack(context, l10n.whatsappQueued);
      }
    } on Failure catch (failure) {
      if (context.mounted) {
        showErrorSnack(context, l10n.failure(failure));
      }
    }
  }

  Future<void> _reprint(BuildContext context) async {
    final fiscal = await _fiscalDocument();
    if (!context.mounted) {
      return;
    }
    final feedbackUrl = await receiptFeedbackUrl(session.id, plate: plate);
    if (!context.mounted) {
      return;
    }
    final data = _receiptFor(fiscal, feedbackUrl);
    await showReceiptSummary(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(context, data),
    );
  }

  Future<FiscalDocSummary?> _fiscalDocument() async {
    if (!serviceLocator.isRegistered<InvoicingRepository>()) {
      return null;
    }
    try {
      return await serviceLocator<InvoicingRepository>().documentForSession(
        session.id,
      );
    } on Failure {
      return null;
    }
  }

  Future<void> _issueInvoice(BuildContext context) async {
    if (!serviceLocator.isRegistered<InvoicingRepository>()) {
      return;
    }
    final repository = serviceLocator<InvoicingRepository>();
    FiscalConfig config;
    try {
      config = await repository.config();
    } on Failure catch (failure) {
      if (context.mounted) {
        showErrorSnack(context, context.l10n.failure(failure));
      }
      return;
    }
    if (!config.enabled || !context.mounted) {
      return;
    }
    final customer = await showFiscalCustomerDialog(context, config: config);
    if (!context.mounted) {
      return;
    }
    try {
      final summary = await repository.issueForSession(
        session.id,
        customer: customer,
      );
      if (context.mounted) {
        showInfoSnack(
          context,
          context.l10n.invoicingIssued(summary.fullNumber),
        );
      }
    } on Failure catch (failure) {
      if (context.mounted) {
        showErrorSnack(context, context.l10n.failure(failure));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final duration = Formatters.duration(
      l10n,
      Duration(seconds: session.durationSeconds),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: Space.sm),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    Formatters.dateTime(session.entryTime),
                    style: textTheme.titleSmall,
                  ),
                ),
                if (session.lotName != null) ...[
                  StatusChip(
                    label: session.lotName!,
                    tone: StatusTone.neutral,
                    icon: Icons.location_on_outlined,
                  ),
                  const SizedBox(width: Space.xs),
                ],
                if (session.lostTicket) ...[
                  StatusChip(
                    label: l10n.lostTicket,
                    tone: StatusTone.warning,
                    icon: Icons.confirmation_number_outlined,
                  ),
                  const SizedBox(width: Space.xs),
                ],
                if (!session.isOpen && session.ticketNumber != null)
                  AppIconButton(
                    tooltip: l10n.actionReprintTicket,
                    icon: Icons.receipt_long_outlined,
                    onPressed: () => _reprint(context),
                  ),
                if (!session.isOpen &&
                    serviceLocator.isRegistered<InvoicingRepository>())
                  AppIconButton(
                    tooltip: l10n.invoicingIssue,
                    icon: Icons.request_quote_outlined,
                    onPressed: () => _issueInvoice(context),
                  ),
                if (!session.isOpen && phone != null)
                  AppIconButton(
                    tooltip: l10n.vehicleSendWhatsapp,
                    icon: Icons.chat_outlined,
                    onPressed: () => _sendWhatsapp(context),
                  ),
                if (session.isOpen)
                  AppIconButton(
                    tooltip: l10n.vehicleChargeAction,
                    icon: Icons.point_of_sale_outlined,
                    onPressed: () => onCharge(context, plate),
                  ),
                if (session.isOpen && phone != null)
                  AppIconButton(
                    tooltip: l10n.vehicleWhatsappReadyAction,
                    icon: Icons.notifications_active_outlined,
                    onPressed: () => _notifyReady(context),
                  ),
                StatusChip(
                  label: session.isOpen ? l10n.statusOpen : l10n.statusClosed,
                  tone: session.isOpen
                      ? StatusTone.warning
                      : StatusTone.success,
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              session.exitTime == null
                  ? '${l10n.vehicleHistoryDuration(duration)} · ${l10n.vehicleHistoryOpen}'
                  : '${Formatters.dateTime(session.exitTime!)} · ${l10n.vehicleHistoryDuration(duration)}',
              style: textTheme.bodySmall,
            ),
            if (session.amountCharged != null) ...[
              const SizedBox(height: Space.sm),
              Row(
                children: [
                  MoneyText(
                    session.amountCharged!,
                    style: textTheme.titleMedium,
                  ),
                  if (session.paymentMethod != null) ...[
                    const SizedBox(width: Space.sm),
                    Text(
                      paymentMethodLabel(l10n, session.paymentMethod),
                      style: textTheme.bodySmall,
                    ),
                  ],
                  const Spacer(),
                  if (session.ticketNumber != null)
                    Text(
                      session.ticketNumber!,
                      style: textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                ],
              ),
            ],
            if (session.photoCount > 0) ...[
              const SizedBox(height: Space.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => showSessionEvidence(
                    context,
                    sessionId: session.id,
                    plate: plate,
                    repository: evidenceRepository,
                  ),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: Text(l10n.vehicleEvidenceAction(session.photoCount)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OwnerDialog extends StatefulWidget {
  const _OwnerDialog({required this.initialName, required this.initialPhone});

  final String initialName;
  final String initialPhone;

  @override
  State<_OwnerDialog> createState() => _OwnerDialogState();
}

class _OwnerDialogState extends State<_OwnerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  late final _phone = TextEditingController(text: widget.initialPhone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _validateName(AppLocalizations l10n, String? value) {
    final name = (value ?? '').trim();
    return name.isEmpty || name.length >= 2 ? null : l10n.errorInvalidOwnerName;
  }

  String? _validatePhone(AppLocalizations l10n, String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    return digits.isEmpty || (digits.length >= 7 && digits.length <= 15)
        ? null
        : l10n.errorInvalidPhone;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.vehicleOwnerTitle),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.vehicleOwnerHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('owner_name'),
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: l10n.vehicleOwnerNameOptional,
                  hintText: l10n.vehicleOwnerNameHint,
                ),
                validator: (value) => _validateName(l10n, value),
              ),
              const SizedBox(height: Space.sm),
              TextFormField(
                key: const Key('owner_phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: l10n.vehiclePhone,
                  hintText: l10n.vehiclePhoneHint,
                ),
                validator: (value) => _validatePhone(l10n, value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context)
                  .pop((name: _name.text.trim(), phone: _phone.text.trim()));
            }
          },
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

class _NotesDialog extends StatefulWidget {
  const _NotesDialog({required this.initial});

  final String initial;

  @override
  State<_NotesDialog> createState() => _NotesDialogState();
}

class _NotesDialogState extends State<_NotesDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.vehicleNotes),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        decoration: InputDecoration(hintText: context.l10n.vehicleNotesHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(context.l10n.actionSave),
        ),
      ],
    );
  }
}
