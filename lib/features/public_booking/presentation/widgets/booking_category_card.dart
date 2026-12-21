import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../domain/entities/public_booking.dart';
import '../booking_helpers.dart';

class BookingCategoryCard extends StatelessWidget {
  const BookingCategoryCard({
    super.key,
    required this.category,
    required this.currency,
    required this.selected,
    required this.onSelect,
  });

  final PublicCategoryAvailability category;
  final String currency;
  final bool selected;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);
    final full = category.isFull;
    final color = full ? scheme.error : status.success;
    final label = full
        ? l10n.bookingFull
        : category.isUnlimited
        ? l10n.bookingUnlimited
        : l10n.bookingAvailable(category.available ?? 0);
    final ratio = category.isUnlimited || category.capacity <= 0
        ? null
        : ((category.available ?? 0) / category.capacity).clamp(0.0, 1.0);
    final price = category.hasPrice
        ? l10n.bookingFromPrice(Money.formatAs(currency, category.hourlyAmount))
        : l10n.bookingPriceUndefined;
    final semantic = '${category.name}: $label. $price';
    return Semantics(
      button: onSelect != null,
      selected: selected,
      label: semantic,
      child: Material(
        color: selected
            ? scheme.primaryContainer
            : theme.cardTheme.color ?? scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(
            color: selected
                ? scheme.primary.withValues(alpha: 0.7)
                : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelect,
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
                        color: selected
                            ? scheme.surfaceContainerLowest
                            : scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Icon(
                        groupIcon(category.group),
                        color: selected
                            ? scheme.primary
                            : scheme.onPrimaryContainer,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        categoryLabel(category.name),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(Icons.check_circle, color: scheme.primary),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: Space.xs),
                Text(
                  price,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (ratio != null) ...[
                  const SizedBox(height: Space.xs),
                  LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(Radii.pill),
                    color: full ? scheme.error : status.success,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
