import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/money/money.dart';
import '../../../../core/money/money_input.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';

/// Cash received: `Exacto` plus the smallest covering bills as one-tap chips,
/// the amount field (autofocus, Enter confirms) and the change (or shortfall)
/// in a large figure so the operator hands back the right amount.
class CashPaymentBox extends StatelessWidget {
  const CashPaymentBox({
    super.key,
    required this.due,
    required this.bills,
    required this.controller,
    required this.received,
    required this.errorText,
    required this.onAmount,
    required this.onChanged,
    required this.onSubmitted,
  });

  final int due;
  final List<int> bills;
  final TextEditingController controller;

  /// Parsed field value (null = empty/invalid).
  final int? received;
  final String? errorText;
  final ValueChanged<int> onAmount;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(Space.sm),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              ActionChip(
                key: const Key('checkout_cash_exact'),
                avatar: const Icon(Icons.done_all, size: 18),
                label: Text(l10n.checkoutCashExact),
                onPressed: () => onAmount(due),
              ),
              for (final bill in bills)
                ActionChip(
                  label: Text(Money.format(bill)),
                  onPressed: () => onAmount(bill),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          TextField(
            key: const Key('checkout_cash_received'),
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: moneyInputFormatters(),
            decoration: InputDecoration(
              labelText: l10n.checkoutCashReceived,
              prefixText: '${Money.currency.symbol} ',
              filled: true,
              fillColor: scheme.surface,
              errorText: errorText,
            ),
            onChanged: (_) => onChanged(),
            onSubmitted: (_) => onSubmitted(),
          ),
          if (received case final received?)
            _InSight(amount: received, child: _change(context, received)),
        ],
      ),
    );
  }

  Widget _change(BuildContext context, int received) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final covered = received >= due;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Expanded(
              child: Text(
                covered ? l10n.checkoutCashChange : l10n.checkoutCashShort,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Text(
              Money.format((received - due).abs()),
              style: theme.textTheme.titleLarge?.copyWith(
                color: covered
                    ? StatusColors.of(context).success
                    : theme.colorScheme.error,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scrolls the change into view as soon as the amount is typed: on a short
/// window it is below the fold of the settlement, under the field.
class _InSight extends StatefulWidget {
  const _InSight({required this.amount, required this.child});

  final int amount;
  final Widget child;

  @override
  State<_InSight> createState() => _InSightState();
}

class _InSightState extends State<_InSight> {
  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(_InSight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.amount != widget.amount) {
      _show();
    }
  }

  void _show() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) {
      unawaited(
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    }
  });

  @override
  Widget build(BuildContext context) => widget.child;
}
