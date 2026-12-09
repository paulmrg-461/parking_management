import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../check_out/domain/entities/capacity_snapshot.dart';

/// Footer of the capacity card: active reservations, the ones about to
/// expire and a shortcut to the reservations list.
class CapacityReservations extends StatelessWidget {
  const CapacityReservations({super.key, required this.capacity});

  final CapacitySnapshot capacity;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: Space.lg),
        Row(
          children: [
            Icon(
              Icons.event_available_outlined,
              size: Space.md + Space.xs / 2,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                l10n.homeReservationsActive(capacity.reservationsActive),
                style: theme.textTheme.bodySmall,
              ),
            ),
            TextButton(
              onPressed: () => context.go('/reservations'),
              child: Text(l10n.homeSeeReservations),
            ),
          ],
        ),
        if (capacity.reservationsExpiring > 0)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: Space.lg),
            child: Text(
              l10n.homeReservationsExpiring(capacity.reservationsExpiring),
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }
}
