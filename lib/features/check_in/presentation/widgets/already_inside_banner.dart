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
      child: Padding(
        padding: const EdgeInsets.only(top: Space.sm),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: error),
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
