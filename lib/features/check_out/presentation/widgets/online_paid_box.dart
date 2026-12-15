import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/tokens.dart';
import '../../domain/entities/check_out_preview.dart';

/// Paid amount and desk balance, so nobody collects the money twice.
class OnlinePaidBox extends StatelessWidget {
  const OnlinePaidBox({
    super.key,
    required this.preview,
    required this.due,
    required this.nothingDue,
  });

  final CheckOutPreview preview;
  final int due;
  final bool nothingDue;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Container(
      key: const Key('checkout_online_box'),
      margin: const EdgeInsets.only(top: Space.sm),
      padding: const EdgeInsets.all(Space.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row(
            theme,
            icon: Icons.qr_code_2_outlined,
            label: l10n.checkOutPaidOnline,
            amount: preview.onlinePaidAmount,
          ),
          const SizedBox(height: Space.xs),
          if (nothingDue)
            Text(l10n.checkOutNoCashDue)
          else ...[
            _row(theme, label: l10n.checkOutBalanceDue, amount: due),
            if (!preview.graceActive)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Text(
                  l10n.checkOutGraceExpired,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _row(
    ThemeData theme, {
    required String label,
    required int amount,
    IconData? icon,
  }) {
    final bold = icon == null;
    final color = theme.colorScheme.onPrimaryContainer;
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, color: color),
          const SizedBox(width: Space.sm),
        ],
        Expanded(
          child: Text(
            label,
            style:
                (bold ? theme.textTheme.bodyMedium : theme.textTheme.titleSmall)
                    ?.copyWith(color: color),
          ),
        ),
        Text(
          Money.format(amount),
          style: theme.textTheme.titleSmall?.copyWith(
            color: color,
            fontWeight: bold ? FontWeight.w700 : null,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
