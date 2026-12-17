import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/metric_card.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../domain/entities/vehicle_history.dart';

/// Identity of the vehicle (plate, state chips, details, owner) plus the two
/// headline numbers: visits and total spent.
class HistoryHeaderCard extends StatelessWidget {
  const HistoryHeaderCard({super.key, required this.history});

  final VehicleHistory history;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final details = [
      history.categoryName,
      if (history.color != null && history.color!.isNotEmpty) history.color!,
      if (history.brand != null && history.brand!.isNotEmpty) history.brand!,
    ].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _PlateRow(history: history),
            if (details.isNotEmpty) ...[
              const SizedBox(height: Space.xs),
              Text(details, style: textTheme.bodyMedium),
            ],
            if (history.ownerName != null && history.ownerName!.isNotEmpty)
              _OwnerLine(name: history.ownerName!),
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
    );
  }
}

/// Plate on its own line and the state chips wrapping under it, so a long
/// plate plus two chips never overflows a 360 dp phone.
class _PlateRow extends StatelessWidget {
  const _PlateRow({required this.history});

  final VehicleHistory history;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: Space.xs,
      runSpacing: Space.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: Space.sm),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: Space.xxs,
            ),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(Radii.sm),
              border: Border.all(
                color: scheme.primary.withValues(alpha: 0.14),
              ),
            ),
            child: PlateText(history.plate, size: PlateSize.large),
          ),
        ),
        if (history.openSessions > 0)
          StatusChip(label: l10n.statusOpen, tone: StatusTone.warning),
        if (history.isBlacklisted)
          StatusChip(
            label: l10n.vehicleBlacklisted,
            tone: StatusTone.warning,
            icon: Icons.block,
          ),
      ],
    );
  }
}

class _OwnerLine extends StatelessWidget {
  const _OwnerLine({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Row(
        children: [
          Icon(
            Icons.person_outline,
            size: Space.md,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: Space.xs),
          Expanded(
            child: Text(
              '${context.l10n.vehicleOwner}: $name',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// Free-text notes about the vehicle, shown under the header.
class HistoryNotesCard extends StatelessWidget {
  const HistoryNotesCard({super.key, required this.notes});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = theme.cardTheme.color ?? scheme.surfaceContainerLow;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: scheme.primary.withValues(alpha: 0.18)),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(base, scheme.primaryContainer, 0.35)!,
                base,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.sticky_note_2_outlined,
                      size: Space.md,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: Space.xs),
                    Text(
                      context.l10n.vehicleNotes,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.xs),
                Text(notes),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
