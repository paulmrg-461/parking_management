import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';

/// The car is already parked: say so (announced as it appears) and offer to
/// charge it right here instead of a duplicate entry.
class AlreadyInsideBanner extends StatelessWidget {
  const AlreadyInsideBanner({
    super.key,
    required this.plate,
    required this.onCharge,
  });

  final String plate;
  final VoidCallback onCharge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        margin: const EdgeInsets.only(top: Space.sm),
        padding: const EdgeInsets.fromLTRB(
          Space.sm,
          Space.xs,
          Space.xs,
          Space.xs,
        ),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(color: error.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: Layout.navIcon, color: error),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                context.l10n.checkInAlreadyInside(plate),
                style: theme.textTheme.bodySmall?.copyWith(color: error),
              ),
            ),
            TextButton(
              key: const Key('check_in_charge_inside'),
              onPressed: onCharge,
              child: Text(context.l10n.checkOutCharge),
            ),
          ],
        ),
      ),
    );
  }
}
