import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/network/connectivity_cubit.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/state/action_result.dart';
import '../../../core/state/submission.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/receipt/payment_method.dart';
import '../../../core/utils/formatters.dart';
import '../../settings/application/pass_renewal_mode.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/filter_bar.dart';
import '../../../core/widgets/list_page_scaffold.dart';
import '../../../core/widgets/metric_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/search_field.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_outcome.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../invoicing/domain/entities/uninvoiced_payment.dart';
import '../../invoicing/presentation/fiscal_notice_controller.dart';
import '../../invoicing/presentation/issue_fiscal_later.dart';
import '../../invoicing/presentation/widgets/fiscal_customer_form.dart';
import '../../invoicing/presentation/widgets/fiscal_notice.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/utils/whatsapp_launcher.dart';
import '../../../core/widgets/plate_text.dart';
import '../../../core/widgets/status_chip.dart';
import '../../settings/application/whatsapp_mode.dart';
import '../../settings/domain/whatsapp_url.dart';
import 'customer_message.dart';
import '../../../core/widgets/already_stored_dialog.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/submission_listener.dart';
import '../../vehicles/domain/entities/vehicle.dart';
import '../application/monthly_passes_cubit.dart';
import '../domain/entities/pass_renewal_offer_summary.dart';
import '../domain/commands/create_monthly_pass_command.dart';
import '../domain/commands/update_monthly_pass_command.dart';
import '../domain/entities/monthly_pass.dart';
import '../domain/entities/monthly_pass_payment.dart';
import 'monthly_pass_dialog.dart';

/// Admin-only reference-data CRUD screen for monthly passes. Plates are
/// resolved once in [MonthlyPassesCubit] (vehicleId → plate map).
class MonthlyPassesPage extends StatefulWidget {
  const MonthlyPassesPage({super.key});

  @override
  State<MonthlyPassesPage> createState() => _MonthlyPassesPageState();
}

class _MonthlyPassesPageState extends State<MonthlyPassesPage> {
  String _query = '';
  bool _onlyActive = false;

  @override
  void initState() {
    super.initState();
    unawaited(context.read<MonthlyPassesCubit>().load());
  }

  @override
  Widget build(BuildContext context) {
    return ListPageScaffold(
      title: context.l10n.monthlyPassesTitle,
      addTooltip: context.l10n.monthlyPassAddTooltip,
      onAdd: () => _showCreateDialog(context),
      onRefresh: context.read<MonthlyPassesCubit>().load,
      body: SubmissionListener<MonthlyPassesCubit, MonthlyPassesState>(
        submissionOf: _submissionOf,
        onSuccess: _confirmAction,
        child: BlocBuilder<MonthlyPassesCubit, MonthlyPassesState>(
          buildWhen: (previous, current) =>
              previous is! MonthlyPassesLoaded ||
              current is! MonthlyPassesLoaded ||
              previous.monthlyPasses != current.monthlyPasses ||
              previous.pendingPayments != current.pendingPayments ||
              previous.uninvoiced != current.uninvoiced ||
              previous.plates != current.plates,
          builder: (context, state) => AsyncView<MonthlyPassesLoaded>(
            status: _status(context, state),
            builder: (loaded) => LayoutBuilder(
              builder: (context, constraints) => Column(
                children: [
                  // With a large text the filters scroll and the list stays.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * .6,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(Space.md),
                      child: Column(
                        children: [
                          _Summary(loaded: loaded),
                          const SizedBox(height: Space.md),
                          FilterBar(
                            summary: context.l10n.monthlyPassesCount(
                              [
                                for (final pass in loaded.monthlyPasses)
                                  if (loaded.matchesPass(pass, _query) &&
                                      (!_onlyActive || _isActive(pass)))
                                    pass,
                              ].length,
                            ),
                            onClear: _query.trim().isEmpty && !_onlyActive
                                ? null
                                : _clearFilters,
                            clearLabel: context.l10n.actionClearFilters,
                            children: [
                              SizedBox(
                                width: 240,
                                child: SearchField(
                                  label: context.l10n.monthlyPassesSearch,
                                  hint: context.l10n.monthlyPassesSearchHint,
                                  onChanged: (value) =>
                                      setState(() => _query = value),
                                ),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: Layout.minTouch,
                                ),
                                child: FilterChip(
                                  selected: _onlyActive,
                                  showCheckmark: false,
                                  avatar: const Icon(
                                    Icons.verified_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    context.l10n.monthlyPassesOnlyActive,
                                  ),
                                  onSelected: (value) =>
                                      setState(() => _onlyActive = value),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(child: _buildList(context, loaded)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _isActive(MonthlyPass pass) =>
      pass.active &&
      monthlyPassStatus(pass, DateTime.now()) == MonthlyPassStatus.active;

  void _clearFilters() => setState(() {
    _query = '';
    _onlyActive = false;
  });

  Widget _buildList(BuildContext context, MonthlyPassesLoaded loaded) {
    final l10n = context.l10n;
    final payments = [
      for (final payment in loaded.pendingPayments)
        if (loaded.matchesPayment(payment, _query)) payment,
    ];
    final uninvoiced = [
      for (final payment in loaded.uninvoiced)
        if (loaded.matchesPlate(payment.plate, _query)) payment,
    ];
    final passes = [
      for (final pass in loaded.monthlyPasses)
        if (loaded.matchesPass(pass, _query) &&
            (!_onlyActive || _isActive(pass)))
          pass,
    ];
    final filtered = _query.trim().isNotEmpty || _onlyActive;
    if (payments.isEmpty && uninvoiced.isEmpty && passes.isEmpty) {
      return EmptyState(
        icon: filtered ? Icons.filter_alt_off_outlined : Icons.search_off,
        title: filtered ? l10n.monthlyPassesFilteredEmpty : null,
        message: filtered && _query.trim().isNotEmpty
            ? l10n.monthlyPassesNoMatch(_query.trim())
            : l10n.monthlyPassesFilteredEmpty,
        action: filtered
            ? FilledButton.tonalIcon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: Text(l10n.actionClearFilters),
              )
            : null,
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: Space.xxl * 2),
      children: [
        if (payments.isNotEmpty) ...[
          SectionHeader(
            icon: Icons.payments_outlined,
            title: l10n.monthlyPassPendingTitle,
            padding: const EdgeInsets.fromLTRB(
              Space.md,
              Space.sm,
              Space.md,
              Space.sm,
            ),
            action: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.sm,
                vertical: Space.xxs,
              ),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              child: Text(
                '${payments.length}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          for (final payment in payments) _PendingPaymentTile(payment: payment),
          const Divider(),
        ],
        if (uninvoiced.isNotEmpty) ...[
          SectionHeader(
            icon: Icons.receipt_long_outlined,
            title: l10n.fiscalUninvoicedTitle,
            padding: const EdgeInsets.fromLTRB(
              Space.md,
              Space.sm,
              Space.md,
              Space.sm,
            ),
          ),
          for (final payment in uninvoiced)
            _UninvoicedPaymentTile(payment: payment),
          const Divider(),
        ],
        if (passes.isNotEmpty) ...[
          SectionHeader(
            icon: Icons.card_membership,
            title: l10n.monthlyPassesList,
            padding: const EdgeInsets.fromLTRB(
              Space.md,
              Space.sm,
              Space.md,
              Space.sm,
            ),
          ),
          for (final pass in passes)
            _MonthlyPassTile(
              monthlyPass: pass,
              plate: loaded.plateOf(pass),
              phone: loaded.phoneOf(pass),
              ownerName: loaded.ownerNameOf(pass),
            ),
        ],
      ],
    );
  }

  AsyncStatus<MonthlyPassesLoaded> _status(
    BuildContext context,
    MonthlyPassesState state,
  ) => switch (state) {
    MonthlyPassesInitial() || MonthlyPassesLoading() => const AsyncLoading(),
    MonthlyPassesFailure(:final message, :final failure) => AsyncFailed(
      context.l10n.errorText(message, failure),
      context.read<MonthlyPassesCubit>().load,
    ),
    MonthlyPassesLoaded(:final monthlyPasses) when monthlyPasses.isEmpty =>
      AsyncEmpty(
        context.l10n.monthlyPassesEmptyHint,
        title: context.l10n.monthlyPassesEmpty,
        icon: Icons.card_membership_outlined,
        action: FilledButton.icon(
          onPressed: () => _showCreateDialog(context),
          icon: const Icon(Icons.add),
          label: Text(context.l10n.monthlyPassAddTooltip),
        ),
      ),
    final MonthlyPassesLoaded loaded => AsyncReady(loaded),
  };

  static Submission? _submissionOf(MonthlyPassesState state) =>
      state is MonthlyPassesLoaded ? state.submission : null;

  /// Confirms creates, edits, deletes and payment collections in text and to
  /// screen readers.
  void _confirmAction(BuildContext context, Object? result) {
    final state = context.read<MonthlyPassesCubit>().state;
    final action = state is MonthlyPassesLoaded ? state.lastAction : null;
    final l10n = context.l10n;
    if (action == MonthlyPassAction.paymentAlreadyStored &&
        result is MonthlyPassPayment) {
      unawaited(_showStoredPayment(context, result));
      return;
    }
    final message = switch (action) {
      MonthlyPassAction.created => l10n.monthlyPassCreated,
      MonthlyPassAction.deleted => l10n.monthlyPassDeleted,
      MonthlyPassAction.payment => l10n.monthlyPassPaymentDone,
      MonthlyPassAction.renewed => l10n.monthlyPassRenewed,
      MonthlyPassAction.renewalLinkSent => l10n.passRenewalLinkQueued,
      MonthlyPassAction.paymentAlreadyStored || null => null,
    };
    if (message == null) {
      return;
    }
    unawaited(SemanticsService.announce(message, Directionality.of(context)));
    showInfoSnack(context, message);
  }

  /// The first attempt did collect it: what was saved, and its invoice when
  /// the lot issues them.
  Future<void> _showStoredPayment(
    BuildContext context,
    MonthlyPassPayment stored,
  ) async {
    final l10n = context.l10n;
    final config = await context
        .read<MonthlyPassesCubit>()
        .paymentFiscalConfig();
    if (!context.mounted) {
      return;
    }
    final issue = await AlreadyStoredDialog.show(
      context,
      AlreadyStoredDialog(
        title: l10n.passPaymentStoredTitle,
        lines: [
          l10n.passPaymentStoredBody(
            Formatters.money(stored.amount),
            paymentMethodLabel(l10n, stored.paymentMethod),
          ),
        ],
        actionLabel: config == null ? null : l10n.invoicingIssue,
      ),
    );
    if (issue && context.mounted) {
      await _issuePassInvoice(context, stored.id, config!);
    }
  }

  void _showCreateDialog(BuildContext context) {
    final cubit = context.read<MonthlyPassesCubit>();
    final state = cubit.state;
    final vehicles = state is MonthlyPassesLoaded
        ? state.vehicles
        : const <Vehicle>[];
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => MonthlyPassDialog(
          vehicles: vehicles,
          monthlyTariffs: state is MonthlyPassesLoaded
              ? state.monthlyTariffByCategory
              : const {},
          onSave: (draft) => cubit.create(
            CreateMonthlyPassCommand(
              vehicleId: draft.vehicleId!,
              startDate: draft.startDate,
              endDate: draft.endDate,
              amount: draft.amount,
              autoRenew: draft.autoRenew,
              autoRenewPaymentMethod: draft.autoRenewPaymentMethod,
            ),
          ),
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.loaded});

  final MonthlyPassesLoaded loaded;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final active = loaded.monthlyPasses
        .where(
          (pass) =>
              pass.active &&
              monthlyPassStatus(pass, now) == MonthlyPassStatus.active,
        )
        .length;
    final pending = loaded.pendingPayments.length;
    final due = loaded.pendingPayments.fold<int>(
      0,
      (sum, payment) => sum + payment.amount,
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: MetricCard(
              icon: Icons.verified_outlined,
              label: l10n.monthlyPassesActive,
              value: '$active',
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: MetricCard(
              icon: Icons.payments_outlined,
              label: l10n.monthlyPassPendingTitle,
              value: '$pending',
              caption: pending == 0 ? null : Formatters.money(due),
              tone: pending == 0 ? MetricTone.neutral : MetricTone.warning,
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyPassTile extends StatelessWidget {
  const _MonthlyPassTile({
    required this.monthlyPass,
    required this.plate,
    this.phone,
    this.ownerName,
  });

  final MonthlyPass monthlyPass;
  final String plate;
  final String? phone;
  final String? ownerName;

  List<Vehicle> _vehicles(BuildContext context) {
    final state = context.read<MonthlyPassesCubit>().state;
    return state is MonthlyPassesLoaded ? state.vehicles : const [];
  }

  Map<int, int> _tariffs(BuildContext context) {
    final state = context.read<MonthlyPassesCubit>().state;
    return state is MonthlyPassesLoaded
        ? state.monthlyTariffByCategory
        : const {};
  }

  PassRenewalOfferSummary? _offerOf(BuildContext context) {
    final state = context.read<MonthlyPassesCubit>().state;
    final id = monthlyPass.id;
    if (state is! MonthlyPassesLoaded || id == null) {
      return null;
    }
    return state.offers[id];
  }

  Future<void> _sendRenewalLink(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<MonthlyPassesCubit>();
    await cubit.sendRenewalLink(monthlyPass);
    if (!context.mounted) {
      return;
    }
    final state = cubit.state;
    final submission = state is MonthlyPassesLoaded ? state.submission : null;
    if (submission is SubmissionFailed) {
      showErrorSnack(
        context,
        l10n.errorText(submission.message, submission.failure),
      );
    }
  }

  Future<void> _notify(BuildContext context) async {
    if (whatsappAutoEnabled(context)) {
      await _queueReminder(context);
      return;
    }
    final url = whatsappUrl(
      phone!,
      text: monthlyPassWhatsappMessage(
        l10n: context.l10n,
        plate: plate,
        monthlyPass: monthlyPass,
      ),
    );
    await openWhatsapp(context, url);
  }

  Future<void> _queueReminder(BuildContext context) async {
    final cubit = context.read<MonthlyPassesCubit>();
    final result = await cubit.enqueueExpiryReminder(
      phone: phone!,
      plate: plate,
      endDateLabel: Formatters.date(monthlyPass.endDate),
    );
    if (!context.mounted) {
      return;
    }
    switch (result) {
      case ActionOk():
        showInfoSnack(context, context.l10n.whatsappQueued);
      case ActionFailed(:final failure):
        showErrorSnack(context, context.l10n.failure(failure));
      case ActionUnavailable():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final period = l10n.monthlyPassPeriod(
      Formatters.date(monthlyPass.startDate),
      Formatters.date(monthlyPass.endDate),
    );
    // The actions leave no room for a large text next to them.
    final below =
        MediaQuery.textScalerOf(context).scale(1) > 1.3 &&
        MediaQuery.sizeOf(context).width < Layout.railBreakpoint;
    final status = monthlyPassStatus(monthlyPass, DateTime.now());
    final (statusLabel, statusTone) = switch (status) {
      MonthlyPassStatus.active => (
        l10n.monthlyPassStatusActive,
        StatusTone.success,
      ),
      MonthlyPassStatus.upcoming => (
        l10n.monthlyPassStatusUpcoming,
        StatusTone.warning,
      ),
      MonthlyPassStatus.expired => (
        l10n.monthlyPassStatusExpired,
        StatusTone.neutral,
      ),
    };
    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.sm),
        title: Wrap(
          spacing: Space.sm,
          runSpacing: Space.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PlateText(plate),
            AnimatedSwitcher(
              duration: Motion.short,
              child: StatusChip(
                key: ValueKey(statusLabel),
                label: statusLabel,
                tone: statusTone,
              ),
            ),
            if (_offerOf(context) case final offer?)
              if (offer.isPaid)
                StatusChip(
                  label: l10n.passRenewalRenewedOnline,
                  tone: StatusTone.success,
                  icon: Icons.autorenew,
                )
              else if (offer.isOpen)
                StatusChip(
                  label: l10n.passRenewalLinkSent,
                  tone: StatusTone.warning,
                  icon: Icons.link,
                ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$period · ${Formatters.money(monthlyPass.amount)}'
              '${monthlyPass.autoRenew ? ' · ${l10n.monthlyPassAutoRenew}' : ''}',
            ),
            if (ownerName != null && ownerName!.isNotEmpty)
              Text(
                '${l10n.vehicleOwner}: $ownerName',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (monthlyPass.active && monthlyPass.needsRenewal())
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _renew(context),
                  icon: const Icon(Icons.event_repeat, size: 18),
                  label: Text(l10n.monthlyPassRenew),
                ),
              ),
            if (below)
              Align(alignment: Alignment.centerRight, child: _actions(context)),
          ],
        ),
        trailing: below ? null : _actions(context),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          label: l10n.monthlyPassActiveLabel(plate),
          child: Switch(
            value: monthlyPass.active,
            onChanged: (_) => _toggle(context),
          ),
        ),
        if (monthlyPass.autoRenew)
          Icon(
            Icons.autorenew,
            color: Theme.of(context).colorScheme.primary,
            semanticLabel: l10n.monthlyPassAutoRenew,
          ),
        if (phone != null && monthlyPass.active)
          AppIconButton(
            icon: Icons.chat_outlined,
            tooltip: l10n.monthlyPassWhatsapp,
            onPressed: () => _notify(context),
          ),
        if (phone != null &&
            monthlyPass.active &&
            passRenewalLinksEnabled(context) &&
            _offerOf(context)?.isPaid != true)
          AppIconButton(
            icon: Icons.link,
            tooltip: l10n.passRenewalSendLink,
            onPressed: () => unawaited(_sendRenewalLink(context)),
          ),
        AppIconButton(
          icon: Icons.edit_outlined,
          tooltip: l10n.monthlyPassEditTooltip(plate),
          onPressed: () => _edit(context),
        ),
        AppIconButton(
          icon: Icons.delete_outline,
          tooltip: l10n.monthlyPassDeleteTooltip(plate),
          onPressed: () => _confirmDelete(context),
        ),
      ],
    );
  }

  void _toggle(BuildContext context) {
    final cubit = context.read<MonthlyPassesCubit>();
    final id = monthlyPass.id!;
    final next = !monthlyPass.active;
    unawaited(cubit.update(UpdateMonthlyPassCommand(id: id, active: next)));
    if (!next) {
      showUndoSnack(
        context,
        message: context.l10n.monthlyPassDeactivated(plate),
        onUndo: () =>
            cubit.update(UpdateMonthlyPassCommand(id: id, active: true)),
      );
    }
  }

  Future<void> _renew(BuildContext context) async {
    final l10n = context.l10n;
    final period = monthlyPass.renewedPeriod();
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.monthlyPassRenewTitle,
        body: l10n.monthlyPassRenewBody(Formatters.date(period.end)),
        confirmLabel: l10n.monthlyPassRenew,
      ),
    );
    if (confirmed && context.mounted) {
      await context.read<MonthlyPassesCubit>().renew(monthlyPass);
    }
  }

  void _edit(BuildContext context) {
    final cubit = context.read<MonthlyPassesCubit>();
    unawaited(
      showDialog<void>(
        context: context,
        builder: (_) => MonthlyPassDialog(
          existing: monthlyPass,
          vehicles: _vehicles(context),
          monthlyTariffs: _tariffs(context),
          onSave: (draft) => cubit.update(
            UpdateMonthlyPassCommand(
              id: monthlyPass.id!,
              startDate: draft.startDate,
              endDate: draft.endDate,
              amount: draft.amount,
              autoRenew: draft.autoRenew,
              autoRenewPaymentMethod: draft.autoRenewPaymentMethod,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final cubit = context.read<MonthlyPassesCubit>();
    final l10n = context.l10n;
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.monthlyPassDeleteTitle,
        body: l10n.monthlyPassDeleteBody(plate),
        confirmLabel: l10n.actionDelete,
        destructive: true,
      ),
    );
    if (confirmed) {
      await cubit.delete(monthlyPass.id!);
    }
  }
}

bool _watchOnline(BuildContext context) {
  try {
    return context.watch<ConnectivityCubit>().state;
  } on ProviderNotFoundException {
    return true;
  }
}

/// A paid charge without a document: the only way back to its invoice.
class _UninvoicedPaymentTile extends StatelessWidget {
  const _UninvoicedPaymentTile({required this.payment});

  final UninvoicedPassPayment payment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      key: Key('uninvoiced_${payment.paymentId}'),
      margin: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.sm),
        leading: const IconTile(icon: Icons.receipt_long_outlined),
        title: Text('${payment.plate} · ${Formatters.money(payment.amount)}'),
        subtitle: Text(
          [
            l10n.fiscalUninvoicedPaid(
              Formatters.date(payment.paidAt.toLocal()),
            ),
            if (payment.invoiceRequested) l10n.fiscalUninvoicedRequested,
          ].join(' · '),
        ),
        trailing: AppIconButton(
          icon: Icons.post_add,
          tooltip: l10n.invoicingIssue,
          onPressed: _watchOnline(context) ? () => _issue(context) : null,
        ),
      ),
    );
  }

  Future<void> _issue(BuildContext context) async {
    final cubit = context.read<MonthlyPassesCubit>();
    final config = await cubit.paymentFiscalConfig();
    if (!context.mounted) {
      return;
    }
    if (config == null) {
      showErrorSnack(context, context.l10n.fiscalConfigUnavailable);
      return;
    }
    await _issuePassInvoice(context, payment.paymentId, config);
  }
}

Future<void> _issuePassInvoice(
  BuildContext context,
  int paymentId,
  FiscalConfig config,
) => issueFiscalLater(
  context,
  request: FiscalRequest(
    source: FiscalSource.passPayment,
    sourceId: paymentId,
    config: config,
  ),
  send: context.read<MonthlyPassesCubit>().issueFiscalLater,
);

class _PendingPaymentTile extends StatelessWidget {
  const _PendingPaymentTile({required this.payment});

  final MonthlyPassPayment payment;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.sm),
        leading: const IconTile(icon: Icons.payments_outlined),
        title: Text('${payment.plate} · ${Formatters.money(payment.amount)}'),
        subtitle: Text(
          '${l10n.monthlyPassDue(Formatters.date(payment.dueDate))} · '
          '${paymentMethodLabel(l10n, payment.paymentMethod)}',
        ),
        trailing: FilledButton(
          onPressed: _watchOnline(context) ? () => _pay(context) : null,
          child: Text(l10n.monthlyPassCharge),
        ),
      ),
    );
  }

  bool _readOnline(BuildContext context) {
    try {
      return context.read<ConnectivityCubit>().state;
    } on ProviderNotFoundException {
      return true;
    }
  }

  Future<void> _pay(BuildContext context) async {
    final cubit = context.read<MonthlyPassesCubit>();
    final online = _readOnline(context);
    // This row leaves the list once the payment is registered.
    final navigator = Navigator.of(context);
    final fiscal = await cubit.paymentFiscalConfig();
    if (!context.mounted) return;
    final choice =
        await showDialog<({PaymentMethod method, FiscalCustomer? customer})>(
          context: context,
          builder: (_) => _PaymentMethodDialog(fiscal: fiscal),
        );
    if (choice == null ||
        !context.mounted ||
        !await cubit.registerPayment(payment.id, choice.method.wire)) {
      return;
    }
    final invoice = FiscalNoticeController(
      await cubit.issuePaymentFiscal(
        payment.id,
        config: fiscal,
        customer: choice.customer,
        online: online,
      ),
      send: cubit.retryPaymentFiscal,
    );
    if (invoice.visible && navigator.mounted) {
      await showFiscalNotice(navigator.context, invoice);
    }
  }
}

class _PaymentMethodDialog extends StatefulWidget {
  const _PaymentMethodDialog({this.fiscal});

  final FiscalConfig? fiscal;

  @override
  State<_PaymentMethodDialog> createState() => _PaymentMethodDialogState();
}

class _PaymentMethodDialogState extends State<_PaymentMethodDialog> {
  PaymentMethod _method = PaymentMethod.cash;
  final _fiscalKey = GlobalKey<FiscalCustomerFormState>();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // The open customer form is taller than a small screen.
      scrollable: true,
      title: Text(context.l10n.paymentMethodTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final method in const [
            PaymentMethod.cash,
            PaymentMethod.card,
            PaymentMethod.transfer,
          ])
            RadioListTile<PaymentMethod>(
              value: method,
              groupValue: _method,
              onChanged: (value) {
                if (value != null) {
                  setState(() => _method = value);
                }
              },
              title: Text(method.label(context.l10n)),
              secondary: Icon(method.icon),
            ),
          if (widget.fiscal case final fiscal? when fiscal.enabled)
            FiscalCustomerForm(key: _fiscalKey, config: fiscal),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () {
            final customer = _fiscalKey.currentState?.customer;
            if (!(_fiscalKey.currentState?.isValid ?? true)) {
              return;
            }
            Navigator.of(context).pop((method: _method, customer: customer));
          },
          child: Text(context.l10n.actionConfirm),
        ),
      ],
    );
  }
}
