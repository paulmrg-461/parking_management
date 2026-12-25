import 'dart:async';

import 'package:flutter/material.dart';

import '../fare/fare_adjustment.dart';
import '../l10n/l10n.dart';
import '../receipt/receipt_data.dart';
import '../theme/status_colors.dart';
import 'pass_receipt_body.dart';
import 'qr_code.dart';
import '../theme/tokens.dart';
import '../receipt/payment_method.dart';
import '../utils/formatters.dart';

export '../receipt/receipt_data.dart';

/// A receipt that can change while it is on screen. [notice] is for the person
/// in front of it: it is not part of [data], so it never reaches a printer.
class LiveReceipt {
  const LiveReceipt({
    required this.changes,
    required this.data,
    required this.notice,
  });

  final Listenable changes;
  final ReceiptData Function() data;
  final Widget? Function() notice;
}

/// Shows [data] as a polished receipt dialog (the "generar recibo" target).
/// [onPrint], when provided, adds an "Imprimir" action (e.g. the print sheet).
/// [live], when provided, replaces [data] on every change.
Future<void> showReceipt(
  BuildContext context,
  ReceiptData data, {
  Future<void> Function()? onPrint,
  LiveReceipt? live,
}) {
  return showDialog<void>(
    context: context,
    // A stray tap must not close a notice the operator has to act on.
    barrierDismissible: live?.notice() == null,
    builder: (_) => _follow(
      live,
      () => _ReceiptDialog(
        data: live?.data() ?? data,
        notice: live?.notice(),
        onPrint: onPrint,
      ),
    ),
  );
}

Widget _follow(LiveReceipt? live, Widget Function() build) => live == null
    ? build()
    : ListenableBuilder(listenable: live.changes, builder: (_, _) => build());

/// Shows a compact, formatted summary with a "Generar recibo" action that
/// opens the full receipt via [showReceipt].
Future<void> showReceiptSummary(
  BuildContext context,
  ReceiptData data, {
  Future<void> Function()? onPrint,
  String? nextActionLabel,
  VoidCallback? onNextAction,
  LiveReceipt? live,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _follow(
      live,
      () => ReceiptSummaryDialog(
        data: live?.data() ?? data,
        onPrint: onPrint,
        nextActionLabel: nextActionLabel,
        onNextAction: onNextAction,
        live: live,
      ),
    ),
  );
}

/// Compact post-action summary (check-in or check-out): formatted dates,
/// duration, a pretty amount, and print / view-receipt actions.
class ReceiptSummaryDialog extends StatelessWidget {
  const ReceiptSummaryDialog({
    super.key,
    required this.data,
    this.onPrint,
    this.nextActionLabel,
    this.onNextAction,
    this.live,
  });

  final ReceiptData data;
  final Future<void> Function()? onPrint;

  /// Optional "keep working" action (e.g. charge the next car). It closes the
  /// summary first, then runs [onNextAction].
  final String? nextActionLabel;
  final VoidCallback? onNextAction;

  /// Shows its notice here and follows the full receipt opened from here.
  final LiveReceipt? live;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);
    final exitTime = data.exitTime;

    return Dialog(
      backgroundColor: theme.brightness == Brightness.dark
          ? scheme.surfaceContainerLow
          : scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Layout.maxForm),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: Layout.iconTileSm,
                    height: Layout.iconTileSm,
                    decoration: BoxDecoration(
                      color: data.pendingSync
                          ? scheme.tertiaryContainer
                          : status.success.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: data.pendingSync
                            ? scheme.tertiary.withValues(alpha: 0.3)
                            : status.success.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(
                      data.pendingSync
                          ? Icons.sync_rounded
                          : Icons.check_rounded,
                      size: Layout.navIcon,
                      color: data.pendingSync
                          ? scheme.onTertiaryContainer
                          : status.success,
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  Flexible(
                    child: Text(
                      data.isCheckOut
                          ? l10n.receiptDoneTitle
                          : l10n.checkInReceiptTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.xs),
              Text(
                data.plate,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                  letterSpacing: 2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: Space.md),
              ReceiptRow(
                label: l10n.receiptEntry,
                value: Formatters.dateTimeFull(data.entryTime),
              ),
              if (data.isCheckOut && exitTime != null) ...[
                ReceiptRow(
                  label: l10n.receiptExit,
                  value: Formatters.dateTimeFull(exitTime),
                ),
                ReceiptRow(
                  label: l10n.receiptDuration,
                  value: Formatters.duration(
                    l10n,
                    exitTime.difference(data.entryTime),
                  ),
                  emphasized: true,
                ),
              ] else if (data.photoCount != null)
                ReceiptRow(
                  label: l10n.receiptPhotos,
                  value: l10n.sessionPhotos(data.photoCount!),
                ),
              const SizedBox(height: Space.md),
              if (data.isCheckOut &&
                  !data.pendingSync &&
                  data.pricingLabel != null)
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: ReceiptRow(
                    label: l10n.receiptRateLine(data.pricingLabel!),
                    value: data.pricingDelta == 0
                        ? ''
                        : '${data.pricingDelta > 0 ? '+' : '-'}'
                              '${Formatters.money(data.pricingDelta.abs())}',
                  ),
                ),
              if (data.isCheckOut &&
                  !data.pendingSync &&
                  data.grossAmount != null) ...[
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: ReceiptRow(
                    label: l10n.fareGross,
                    value: Formatters.money(data.grossAmount!),
                  ),
                ),
                for (final line in data.adjustments)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: ReceiptRow(
                      label: line.type == FareAdjustmentType.reward
                          ? l10n.loyaltyRewardLine
                          : l10n.fareAdjustmentMerchant(line.label),
                      value: '-${Formatters.money(line.amount)}',
                    ),
                  ),
              ],
              if (!data.pendingSync && data.loyaltyRequired != null)
                ReceiptRow(
                  label: data.loyaltyRewardEarned
                      ? l10n.loyaltyRewardEarned
                      : l10n.loyaltyVisitOf(
                          (data.loyaltyVisits ?? 0) + 1,
                          data.loyaltyRequired!,
                        ),
                  value: '',
                ),
              if (data.pendingSync)
                _PendingNotice(
                  message: _queuedMessage(l10n, data),
                  status: status,
                )
              else if (data.isCheckOut && data.amountCharged != null)
                ReceiptAmount(
                  amount: data.amountCharged!,
                  label: l10n.receiptAmount,
                ),
              if (data.isCheckOut &&
                  !data.pendingSync &&
                  data.discountAmount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: ReceiptRow(
                    label: l10n.receiptDiscount,
                    value: '-${Formatters.money(data.discountAmount)}',
                  ),
                ),
              if (data.isCheckOut &&
                  !data.pendingSync &&
                  data.paymentMethod != null)
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: ReceiptRow(
                    label: l10n.receiptPayment,
                    value: paymentMethodLabel(
                      l10n,
                      data.paymentMethod,
                      cardType: data.cardType,
                    ),
                  ),
                ),
              if (data.isCheckOut &&
                  !data.pendingSync &&
                  data.onlinePaidAmount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: ReceiptRow(
                    label: l10n.receiptPaidOnline,
                    value: Formatters.money(data.onlinePaidAmount),
                  ),
                ),
              if (data.isCheckOut &&
                  !data.pendingSync &&
                  data.ticketNumber != null)
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: ReceiptRow(
                    label: l10n.receiptTicket,
                    value: data.ticketNumber!,
                    valueStyle: theme.textTheme.labelLarge?.copyWith(
                      fontFamily: 'monospace',
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              if (live?.notice() case final notice?) ...[
                const SizedBox(height: Space.md),
                notice,
              ],
              const SizedBox(height: Space.lg),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: Space.sm,
                runSpacing: Space.xs,
                children: _actions(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// With a printer the primary action prints the ticket and the full
  /// receipt becomes a secondary "Ver recibo"; otherwise generating the
  /// receipt stays the primary action.
  List<Widget> _actions(BuildContext context) {
    final l10n = context.l10n;
    final printTicket = onPrint;
    return [
      if (nextActionLabel != null && onNextAction != null)
        FilledButton.tonalIcon(
          onPressed: () {
            Navigator.of(context).pop();
            onNextAction!();
          },
          icon: const Icon(Icons.play_arrow),
          label: Text(nextActionLabel!),
        ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(l10n.receiptClose),
      ),
      if (printTicket == null)
        FilledButton.icon(
          onPressed: () => _openReceipt(context),
          icon: const Icon(Icons.receipt_long),
          label: Text(l10n.receiptGenerate),
        )
      else ...[
        TextButton.icon(
          onPressed: () => _openReceipt(context),
          icon: const Icon(Icons.receipt_long),
          label: Text(l10n.receiptView),
        ),
        FilledButton.icon(
          onPressed: () => _closeThenPrint(context, printTicket),
          icon: const Icon(Icons.print),
          label: Text(l10n.printReceipt),
        ),
      ],
    ];
  }

  void _openReceipt(BuildContext context) {
    Navigator.of(context).pop();
    unawaited(showReceipt(context, data, onPrint: onPrint, live: live));
  }
}

/// Closes the dialog first: the print sheet must not stack behind it.
void _closeThenPrint(BuildContext context, Future<void> Function() onPrint) {
  Navigator.of(context).pop();
  WidgetsBinding.instance.addPostFrameCallback((_) => onPrint());
}

class _ReceiptDialog extends StatelessWidget {
  const _ReceiptDialog({required this.data, this.notice, this.onPrint});

  final ReceiptData data;
  final Widget? notice;
  final Future<void> Function()? onPrint;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.lg,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Layout.maxForm),
        child: Material(
          color: Theme.of(context).brightness == Brightness.dark
              ? scheme.surfaceContainerLow
              : scheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(Radii.lg),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (notice case final notice?) ...[
                    notice,
                    const SizedBox(height: Space.lg),
                  ],
                  ReceiptCard(data: data),
                  const SizedBox(height: Space.lg),
                  if (onPrint != null) ...[
                    OutlinedButton.icon(
                      onPressed: () => _closeThenPrint(context, onPrint!),
                      icon: const Icon(Icons.print),
                      label: Text(l10n.printReceipt),
                    ),
                    const SizedBox(height: Space.sm),
                  ],
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.check),
                    label: Text(l10n.receiptClose),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A polished receipt: header, dashed rule, detail rows, an emphasized
/// amount (check-out) or a pending-sync notice, and a footer signature.
class ReceiptCard extends StatelessWidget {
  const ReceiptCard({super.key, required this.data});

  final ReceiptData data;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Header(data: data),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: Space.md),
          child: _DashedDivider(),
        ),
        if (data.pass != null)
          PassReceiptBody(data: data)
        else if (data.isCheckOut) ...[
          ReceiptRow(
            label: l10n.receiptEntry,
            value: Formatters.dateTimeFull(data.entryTime),
          ),
          if (data.exitTime != null)
            ReceiptRow(
              label: l10n.receiptExit,
              value: Formatters.dateTimeFull(data.exitTime!),
            ),
          if (data.exitTime != null)
            ReceiptRow(
              label: l10n.receiptDuration,
              value: Formatters.duration(
                l10n,
                data.exitTime!.difference(data.entryTime),
              ),
              emphasized: true,
            ),
        ] else ...[
          ReceiptRow(
            label: l10n.receiptEntry,
            value: Formatters.dateTimeFull(data.entryTime),
          ),
          if (data.photoCount != null)
            ReceiptRow(
              label: l10n.receiptPhotos,
              value: l10n.sessionPhotos(data.photoCount!),
            ),
        ],
        if (data.isCheckOut && !data.pendingSync && data.pricingLabel != null)
          ReceiptRow(
            label: l10n.receiptRateLine(data.pricingLabel!),
            value: data.pricingDelta == 0
                ? ''
                : '${data.pricingDelta > 0 ? '+' : '-'}'
                      '${Formatters.money(data.pricingDelta.abs())}',
          ),
        if (data.isCheckOut &&
            !data.pendingSync &&
            data.grossAmount != null) ...[
          ReceiptRow(
            label: l10n.fareGross,
            value: Formatters.money(data.grossAmount!),
          ),
          for (final line in data.adjustments)
            ReceiptRow(
              label: line.type == FareAdjustmentType.reward
                  ? l10n.loyaltyRewardLine
                  : l10n.fareAdjustmentMerchant(line.label),
              value: '-${Formatters.money(line.amount)}',
            ),
        ],
        if (!data.pendingSync && data.loyaltyRequired != null)
          ReceiptRow(
            label: data.loyaltyRewardEarned
                ? l10n.loyaltyRewardEarned
                : l10n.loyaltyVisitOf(
                    (data.loyaltyVisits ?? 0) + 1,
                    data.loyaltyRequired!,
                  ),
            value: '',
          ),
        if (data.pendingSync)
          _PendingNotice(message: _queuedMessage(l10n, data), status: status)
        else if (data.isCheckOut && data.amountCharged != null)
          ReceiptAmount(amount: data.amountCharged!, label: l10n.receiptAmount),
        if (data.isCheckOut && !data.pendingSync && data.discountAmount > 0)
          ReceiptRow(
            label: l10n.receiptDiscount,
            value: '-${Formatters.money(data.discountAmount)}',
          ),
        if (data.isCheckOut && !data.pendingSync && data.paymentMethod != null)
          ReceiptRow(
            label: l10n.receiptPayment,
            value: paymentMethodLabel(
              l10n,
              data.paymentMethod,
              cardType: data.cardType,
            ),
          ),
        if (data.isCheckOut && !data.pendingSync && data.onlinePaidAmount > 0)
          ReceiptRow(
            label: l10n.receiptPaidOnline,
            value: Formatters.money(data.onlinePaidAmount),
          ),
        if (data.isCheckOut && !data.pendingSync && data.cashReceived != null)
          ReceiptRow(
            label: l10n.receiptCashReceived,
            value: Formatters.money(data.cashReceived!),
          ),
        if (data.isCheckOut && !data.pendingSync && data.cashChange != null)
          ReceiptRow(
            label: l10n.receiptChange,
            value: Formatters.money(data.cashChange!),
          ),
        if (data.isCheckOut && !data.pendingSync && data.ticketNumber != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.md),
            child: ReceiptRow(
              label: l10n.receiptTicket,
              value: data.ticketNumber!,
              valueStyle: theme.textTheme.labelLarge?.copyWith(
                fontFamily: 'monospace',
                fontFeatures: const [FontFeature.tabularFigures()],
                letterSpacing: 1,
              ),
            ),
          ),
        if (data.isCheckOut &&
            (data.fiscalNumber != null || data.fiscalPending)) ...[
          const SizedBox(height: Space.md),
          Text(
            data.fiscalType == 'invoice'
                ? l10n.fiscalInvoiceTitle
                : l10n.fiscalPosTitle,
            style: theme.textTheme.labelLarge,
          ),
          if (data.fiscalNumber != null)
            ReceiptRow(label: l10n.receiptTicket, value: data.fiscalNumber!),
          if (data.cufe != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                '${l10n.fiscalCufe}: ${data.cufe}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          if (data.fiscalPending)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(l10n.receiptFiscalPending),
            ),
          if (data.fiscalQr != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: QrCode(data: data.fiscalQr!, size: 88),
            ),
        ],
        if (data.kind == ReceiptKind.checkIn) ...[
          const SizedBox(height: Space.md),
          Center(
            child: Semantics(
              label: l10n.receiptQrHint,
              child: QrCode(
                data: data.plate,
                size: 176,
                semanticLabel: l10n.receiptQrHint,
              ),
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(
            l10n.receiptQrHint,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (!data.pendingSync && data.evidenceUrl != null) ...[
          const SizedBox(height: Space.md),
          Center(
            child: Semantics(
              label: l10n.receiptEvidenceHint,
              child: QrCode(
                data: data.evidenceUrl!,
                size: 88,
                semanticLabel: l10n.receiptEvidenceHint,
              ),
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(
            l10n.receiptEvidenceHint,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        if (!data.pendingSync && data.feedbackUrl != null) ...[
          const SizedBox(height: Space.md),
          Center(
            child: Semantics(
              label: l10n.receiptFeedbackHint,
              child: QrCode(
                data: data.feedbackUrl!,
                size: 88,
                semanticLabel: l10n.receiptFeedbackHint,
              ),
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(
            l10n.receiptFeedbackHint,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        const Divider(height: 1),
        const SizedBox(height: Space.sm),
        Text(
          l10n.receiptGeneratedAt(Formatters.dateTimeFull(DateTime.now())),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.data});

  final ReceiptData data;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);

    final icon = switch (data.kind) {
      ReceiptKind.checkIn => Icons.login_rounded,
      ReceiptKind.checkOut when data.pendingSync => Icons.sync_rounded,
      ReceiptKind.checkOut => Icons.logout_rounded,
      ReceiptKind.passPayment => Icons.card_membership,
    };

    final circleColor = data.pendingSync
        ? status.pending.withValues(alpha: 0.15)
        : scheme.primaryContainer;
    final iconColor = data.pendingSync
        ? status.pending
        : scheme.onPrimaryContainer;

    final kicker = switch (data.kind) {
      ReceiptKind.checkIn => l10n.checkInReceiptTitle,
      ReceiptKind.checkOut => l10n.receiptDoneTitle,
      ReceiptKind.passPayment => l10n.passReceiptTitle,
    };

    return Column(
      children: [
        Container(
          width: Space.xxl,
          height: Space.xxl,
          decoration: BoxDecoration(shape: BoxShape.circle, color: circleColor),
          child: Icon(icon, color: iconColor),
        ),
        const SizedBox(height: Space.sm),
        Text(
          kicker.toUpperCase(),
          textAlign: TextAlign.center,
          style: theme.textTheme.labelLarge?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(
          data.plate,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontFamily: 'monospace',
            fontWeight: FontWeight.w600,
            letterSpacing: 2,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// A label → value row, used across receipt variants.
class ReceiptRow extends StatelessWidget {
  const ReceiptRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
    this.valueStyle,
  });

  final String label;
  final String value;
  final bool emphasized;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle = emphasized
        ? theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)
        : theme.textTheme.bodyMedium;
    final effectiveValueStyle =
        (emphasized
                ? theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  )
                : theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ))
            ?.merge(valueStyle);

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: _LabelAndValue(
          label: Text(
            label,
            style: labelStyle?.copyWith(color: scheme.onSurfaceVariant),
          ),
          value: Text(value, style: effectiveValueStyle),
        ),
      ),
    );
  }
}

/// The amount of a receipt, on its own colored block.
class ReceiptAmount extends StatelessWidget {
  const ReceiptAmount({super.key, required this.amount, required this.label});

  final int amount;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: Space.md),
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Semantics(
        label: '$label ${Formatters.money(amount)}',
        child: _LabelAndValue(
          label: Text(
            label.toUpperCase(),
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w600,
              letterSpacing: 1,
            ),
          ),
          value: Text(
            Formatters.money(amount),
            style: theme.textTheme.headlineSmall?.copyWith(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// Both ends of a line; the value goes below when they do not fit in it.
class _LabelAndValue extends StatelessWidget {
  const _LabelAndValue({required this.label, required this.value});

  final Widget label;
  final Widget value;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.md,
      children: [label, value],
    ),
  );
}

String _queuedMessage(AppLocalizations l10n, ReceiptData data) =>
    data.isCheckOut ? l10n.receiptQueued : l10n.checkInQueued(data.plate);

class _PendingNotice extends StatelessWidget {
  const _PendingNotice({required this.message, required this.status});

  final String message;
  final StatusColors status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: Space.md),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      decoration: BoxDecoration(
        color: status.pending,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Semantics(
        label: message,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_upload_outlined,
              size: 18,
              color: status.onPending,
              semanticLabel: null,
            ),
            const SizedBox(width: Space.xs),
            Flexible(
              child: Text(
                message,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: status.onPending,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedDivider extends StatelessWidget {
  const _DashedDivider();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: const Size(double.infinity, 1),
        painter: _DashPainter(Theme.of(context).colorScheme.outlineVariant),
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = size.height
      ..strokeCap = StrokeCap.round;
    const dashWidth = 6.0;
    const dashGap = 4.0;
    var x = 0.0;
    while (x < size.width) {
      final end = (x + dashWidth).clamp(0.0, size.width);
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(end, size.height / 2),
        paint,
      );
      x += dashWidth + dashGap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter oldDelegate) =>
      oldDelegate.color != color;
}
