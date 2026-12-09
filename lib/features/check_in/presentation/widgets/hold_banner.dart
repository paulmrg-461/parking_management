import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../reservations/domain/entities/reservation.dart';

/// "This plate has a reservation" banner with a cancel action.
class HoldBanner extends StatelessWidget {
  const HoldBanner({super.key, required this.hold, required this.onCancel});

  final Reservation hold;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme;
    final color = scheme.onTertiaryContainer;
    return Material(
      color: scheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(Radii.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.sm,
          Space.sm,
          Space.xs,
          Space.sm,
        ),
        child: Row(
          children: [
            Icon(Icons.event_available, size: 20, color: color),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.checkInHoldTitle,
                    style: style.labelLarge?.copyWith(color: color),
                  ),
                  Text(
                    l10n.reservationUntil(
                      Formatters.dateTime(hold.reservedUntil.toLocal()),
                    ),
                    style: style.bodySmall?.copyWith(color: color),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onCancel,
              child: Text(l10n.reservationCancel),
            ),
          ],
        ),
      ),
    );
  }
}
