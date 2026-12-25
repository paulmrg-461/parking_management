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
    this.adminOnly = const {},
  });

  final PaymentMethod selected;

  /// The server rejects a lost ticket paid by monthly pass.
  final bool lostTicket;

  /// The server takes these only from an admin of the lot.
  final Set<PaymentMethod> adminOnly;
  final CardType cardType;
  final ValueChanged<PaymentMethod> onMethod;
  final ValueChanged<CardType> onCardType;

  bool _isEnabled(PaymentMethod method) =>
      !adminOnly.contains(method) &&
      !(lostTicket && method == PaymentMethod.monthlyPass);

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
                  final enabled = _isEnabled(method);
                  final foreground = !enabled
                      ? theme.disabledColor
                      : isSelected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface;
                  final chip = ChoiceChip(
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
                    onSelected: enabled ? (_) => onMethod(method) : null,
                  );
                  return adminOnly.contains(method)
                      ? Tooltip(
                          message: adminOnlyReason(l10n, adminOnly),
                          triggerMode: TooltipTriggerMode.tap,
                          child: chip,
                        )
                      : chip;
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

/// Why [methods] are disabled, and what happens with a pass the desk does not
/// see.
String adminOnlyReason(AppLocalizations l10n, Set<PaymentMethod> methods) =>
    methods.contains(PaymentMethod.monthlyPass)
    ? l10n.checkoutAdminOnlyNoPass
    : l10n.checkoutAdminOnlyExempt;

/// [adminOnlyReason] in sight. The dialog shows it under the cash box: between
/// both it pushed the methods out of a short screen.
class AdminOnlyHint extends StatelessWidget {
  const AdminOnlyHint(this.methods, {super.key});

  final Set<PaymentMethod> methods;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.lock_outline, size: 18, color: color),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            adminOnlyReason(context.l10n, methods),
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
