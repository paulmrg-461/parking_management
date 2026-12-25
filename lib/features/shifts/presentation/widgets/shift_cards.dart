import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/money/money.dart';
import '../../../../core/money/money_input.dart';
import '../../../../core/sync/sync_status_cubit.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/icon_tile.dart';
import '../../../../core/widgets/metric_card.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../application/shift_cubit.dart';
import '../../domain/entities/shift_summary.dart';
import 'shift_dialogs.dart';
import 'shift_export.dart';

class OpenShiftForm extends StatefulWidget {
  const OpenShiftForm({super.key, required this.online});

  final bool online;

  @override
  State<OpenShiftForm> createState() => _OpenShiftFormState();
}

class _OpenShiftFormState extends State<OpenShiftForm> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController(text: '0');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    unawaited(
      context.read<ShiftCubit>().open(Money.parse(_controller.text.trim()) ?? 0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconTile(icon: Icons.lock_outline),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.shiftNoOpen,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          l10n.shiftOpeningHint,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _controller,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => widget.online ? _open() : null,
                inputFormatters: moneyInputFormatters(),
                decoration: InputDecoration(
                  labelText: l10n.shiftOpeningFloat,
                  prefixText: '${Money.currency.symbol} ',
                ),
                validator: (value) {
                  final amount = Money.parse(value);
                  return amount == null || amount < 0
                      ? l10n.invalidAmount
                      : null;
                },
              ),
              const SizedBox(height: Space.md),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Layout.minTouch),
                child: FilledButton.icon(
                  onPressed: widget.online ? _open : null,
                  icon: const Icon(Icons.lock_open),
                  label: Text(l10n.shiftOpen),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OpenShiftCard extends StatelessWidget {
  const OpenShiftCard({super.key, required this.shift, required this.online});

  final ShiftSummary shift;
  final bool online;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(icon: Icons.point_of_sale),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.shiftOpenTitle, style: textTheme.titleMedium),
                      Text(
                        l10n.shiftOpenedAt(
                          Formatters.dateTimeFull(shift.openedAt),
                        ),
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                StatusChip(label: l10n.statusOpen, tone: StatusTone.success),
              ],
            ),
            const SizedBox(height: Space.md),
            _ExpectedCashHero(amount: shift.expectedCash),
            const SizedBox(height: Space.md),
            MetricRow(
              label: l10n.shiftOpeningFloat,
              amount: shift.openingFloat,
            ),
            MetricRow(label: l10n.shiftSales, amount: shift.revenue),
            MetricRow(label: l10n.shiftCashSales, amount: shift.cashSales),
            if (shift.onlineSales > 0)
              MetricRow(
                label: l10n.shiftOnlineSales,
                amount: shift.onlineSales,
              ),
            MetricRow(
              label: l10n.shiftPassPayments,
              amount: shift.passPayments,
            ),
            MetricRow(label: l10n.shiftPassCash, amount: shift.passCashSales),
            MetricRow(label: l10n.shiftWithdrawals, amount: shift.withdrawals),
            MetricRow(label: l10n.shiftDeposits, amount: shift.deposits),
            MetricRow(label: l10n.shiftDiscounts, amount: shift.discounts),
            const Divider(),
            MetricRow(
              label: l10n.shiftSessions,
              amount: shift.sessionCount,
              money: false,
            ),
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                OutlinedButton.icon(
                  onPressed: online
                      ? () => _movement(context, 'withdrawal')
                      : null,
                  icon: const Icon(Icons.remove),
                  label: Text(l10n.shiftWithdraw),
                ),
                OutlinedButton.icon(
                  onPressed: online
                      ? () => _movement(context, 'deposit')
                      : null,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.shiftDeposit),
                ),
                FilledButton.icon(
                  onPressed: online ? () => _close(context) : null,
                  icon: const Icon(Icons.lock),
                  label: Text(l10n.shiftClose),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _movement(BuildContext context, String type) async {
    final result = await showDialog<MovementResult>(
      context: context,
      builder: (_) =>
          CashMovementDialog(type: type, expected: shift.expectedCash),
    );
    if (result != null && context.mounted) {
      await context.read<ShiftCubit>().addMovement(
        type: type,
        amount: result.amount,
        reason: result.reason,
      );
    }
  }

  /// A queued charge goes to the shift that is open when it is sent. Sends the
  /// queue first; answers whether to go on when something stays behind.
  Future<bool> _chargesSent(BuildContext context) async {
    final queue = _queueOf(context);
    if (queue == null || queue.state.pendingCharges == 0) {
      return true;
    }
    final shifts = context.read<ShiftCubit>();
    await queue.syncNow();
    await shifts.refresh();
    final left = queue.state.pendingCharges;
    if (left == 0 || !context.mounted) {
      return context.mounted;
    }
    final l10n = context.l10n;
    return ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.shiftPendingTitle,
        body: l10n.shiftPendingBody(left),
        confirmLabel: l10n.shiftClose,
        destructive: true,
      ),
    );
  }

  static SyncStatusCubit? _queueOf(BuildContext context) {
    try {
      return context.read<SyncStatusCubit>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _close(BuildContext context) async {
    if (!await _chargesSent(context) || !context.mounted) {
      return;
    }
    final l10n = context.l10n;
    // Not the one of this widget: sending the queue may have changed it.
    final shift = context.read<ShiftCubit>().state.current ?? this.shift;
    final result = await showDialog<CloseResult>(
      context: context,
      builder: (_) => CloseShiftDialog(expected: shift.expectedCash),
    );
    if (result == null || !context.mounted) {
      return;
    }
    final difference = result.counted - shift.expectedCash;
    if (difference != 0) {
      // Closing with a mismatch is legitimate (tips, mistakes) but never
      // accidental.
      final confirmed = await ConfirmDialog.show(
        context,
        ConfirmDialog(
          title: l10n.shiftDifferenceConfirmTitle,
          body: l10n.shiftDifferenceConfirmBody(Formatters.money(difference)),
          confirmLabel: l10n.shiftClose,
          destructive: true,
        ),
      );
      if (!confirmed || !context.mounted) {
        return;
      }
    }
    await context.read<ShiftCubit>().closeShift(
      countedCash: result.counted,
      notes: result.notes,
    );
  }
}

class ClosedShiftCard extends StatelessWidget {
  const ClosedShiftCard({super.key, required this.shift});

  final ShiftSummary shift;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final difference = shift.difference ?? 0;
    final balanced = difference == 0;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: Layout.iconTile,
                  height: Layout.iconTile,
                  decoration: BoxDecoration(
                    color: balanced
                        ? scheme.primaryContainer
                        : scheme.errorContainer,
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: Icon(
                    balanced
                        ? Icons.lock_outline
                        : Icons.warning_amber_outlined,
                    size: 20,
                    color: balanced
                        ? scheme.onPrimaryContainer
                        : scheme.onErrorContainer,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.shiftClosedTitle,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        l10n.shiftClosedHint,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                StatusChip(
                  label: balanced
                      ? l10n.shiftReconciliation
                      : l10n.shiftDifference,
                  tone: balanced ? StatusTone.success : StatusTone.warning,
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: MetricCard(
                      icon: Icons.payments_outlined,
                      label: l10n.shiftExpectedCash,
                      value: Formatters.money(shift.expectedCash),
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: MetricCard(
                      icon: Icons.point_of_sale,
                      label: l10n.shiftCountedCash,
                      value: Formatters.money(shift.countedCash ?? 0),
                      tone: balanced ? MetricTone.neutral : MetricTone.warning,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            Row(
              children: [
                Text(
                  balanced
                      ? l10n.shiftDifference
                      : '${l10n.shiftDifference} · '
                            '${difference > 0 ? l10n.shiftSurplus : l10n.shiftShortfall}',
                ),
                const Spacer(),
                MoneyText(
                  difference,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: balanced ? scheme.primary : scheme.error,
                  ),
                ),
              ],
            ),
            if (shift.notes != null && shift.notes!.isNotEmpty) ...[
              const SizedBox(height: Space.sm),
              Text(shift.notes!),
            ],
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => exportShiftPdf(context, shift),
                icon: const Icon(Icons.ios_share),
                label: Text(l10n.actionExportPdf),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HistoryTile extends StatelessWidget {
  const HistoryTile({super.key, required this.shift});

  final ShiftSummary shift;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final difference = shift.difference ?? 0;
    final balanced = difference == 0;
    return Card(
      margin: const EdgeInsets.only(bottom: Space.sm),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: shift.isOpen ? null : () => _adjust(context),
        leading: CircleAvatar(
          backgroundColor: shift.isOpen
              ? scheme.primaryContainer
              : balanced
              ? scheme.surfaceContainerHighest
              : scheme.errorContainer,
          child: Icon(
            shift.isOpen
                ? Icons.lock_open
                : balanced
                ? Icons.check
                : Icons.warning_amber_outlined,
            size: 20,
            color: shift.isOpen
                ? scheme.onPrimaryContainer
                : balanced
                ? scheme.onSurfaceVariant
                : scheme.onErrorContainer,
          ),
        ),
        title: Text(
          Formatters.dateTime(shift.openedAt),
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${l10n.shiftSales}: ${Formatters.money(shift.revenue)}'),
            Text(
              '${l10n.shiftDifference}: ${Formatters.money(difference)}',
              style: TextStyle(
                color: balanced ? null : scheme.error,
                fontWeight: balanced ? null : FontWeight.w600,
              ),
            ),
          ],
        ),
        isThreeLine: true,
        trailing: shift.isOpen
            ? Icon(Icons.lock_open, color: scheme.primary)
            : PopupMenuButton<String>(
                tooltip: context.l10n.shiftMoreActions,
                onSelected: (action) => action == 'export'
                    ? exportShiftPdf(context, shift)
                    : _adjust(context),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'export',
                    child: Text(context.l10n.actionExportPdf),
                  ),
                  PopupMenuItem(
                    value: 'adjust',
                    child: Text(context.l10n.shiftAdjust),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _adjust(BuildContext context) async {
    final result = await showDialog<CloseResult>(
      context: context,
      builder: (_) => AdjustShiftDialog(expected: shift.expectedCash),
    );
    if (result != null && context.mounted) {
      await context.read<ShiftCubit>().adjust(
        shiftId: shift.id,
        countedCash: result.counted,
        reason: result.notes ?? '',
      );
    }
  }
}

class MetricRow extends StatelessWidget {
  const MetricRow({
    super.key,
    required this.label,
    required this.amount,
    this.bold = false,
    this.money = true,
  });

  final String label;
  final int amount;
  final bool bold;
  final bool money;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? Theme.of(context).textTheme.titleMedium
        : Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          // Long labels wrap instead of overflowing on 360-400 dp phones.
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: Space.sm),
          if (money)
            MoneyText(amount, style: style)
          else
            Text('$amount', style: style),
        ],
      ),
    );
  }
}

/// The number the operator reconciles against, promoted above the breakdown.
class _ExpectedCashHero extends StatelessWidget {
  const _ExpectedCashHero({required this.amount});

  final int amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      key: const Key('shift_expected_hero'),
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.lg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer,
            Color.lerp(
              scheme.primaryContainer,
              scheme.secondaryContainer,
              0.55,
            )!,
          ],
        ),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
      ),
      child: Row(
        children: [
          Icon(Icons.payments_outlined, color: scheme.onPrimaryContainer),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              context.l10n.shiftExpectedCash,
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.onPrimaryContainer,
              ),
            ),
          ),
          MoneyText(
            amount,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
