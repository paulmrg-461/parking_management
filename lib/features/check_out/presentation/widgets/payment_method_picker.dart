import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/receipt/payment_method.dart';
import '../../../../core/theme/tokens.dart';

/// Payment method chips (four methods do not fit a segmented control on a
/// phone: they wrap to two rows) plus the card type when paying by card.
class PaymentMethodPicker extends StatelessWidget {
  const PaymentMethodPicker({
    super.key,
    required this.selected,
    required this.lostTicket,
    required this.cardType,
    required this.onMethod,
    required this.onCardType,
  });

  final PaymentMethod selected;

  /// The server rejects a lost ticket paid by monthly pass.
  final bool lostTicket;
  final CardType cardType;
  final ValueChanged<PaymentMethod> onMethod;
  final ValueChanged<CardType> onCardType;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labelStyle = theme.textTheme.labelLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.paymentMethodTitle, style: labelStyle),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final method in PaymentMethod.values)
              Builder(
                builder: (context) {
                  final isSelected = selected == method;
                  final foreground = isSelected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface;
                  return ChoiceChip(
                    selected: isSelected,
                    showCheckmark: false,
                    selectedColor: scheme.primaryContainer,
                    backgroundColor: scheme.surfaceContainerHigh,
                    side: BorderSide(
                      color: isSelected
                          ? scheme.primary.withValues(alpha: 0.55)
                          : scheme.outlineVariant,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Radii.pill),
                    ),
                    avatar: Icon(method.icon, size: 18, color: foreground),
                    label: Text(
                      method.label(l10n),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onSelected: lostTicket && method == PaymentMethod.monthlyPass
                        ? null
                        : (_) => onMethod(method),
                  );
                },
              ),
          ],
        ),
        if (selected == PaymentMethod.card) ...[
          const SizedBox(height: Space.sm),
          Text(l10n.checkoutCardType, style: labelStyle),
          const SizedBox(height: Space.xs),
          SegmentedButton<CardType>(
            showSelectedIcon: false,
            segments: [
              for (final kind in CardType.values)
                ButtonSegment(
                  value: kind,
                  icon: Icon(kind.icon),
                  label: Text(kind.label(l10n)),
                ),
            ],
            selected: {cardType},
            onSelectionChanged: (selection) => onCardType(selection.first),
          ),
        ],
      ],
    );
  }
}
