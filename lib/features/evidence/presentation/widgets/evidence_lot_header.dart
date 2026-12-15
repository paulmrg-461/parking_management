import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../domain/entities/public_evidence.dart';

/// Site identity and contact line above the session details.
class EvidenceLotHeader extends StatelessWidget {
  const EvidenceLotHeader({super.key, required this.lot});

  final PublicLotContact lot;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final details = [
      if (lot.address.isNotEmpty) lot.address,
      if (lot.schedule.isNotEmpty) lot.schedule,
    ].join(' · ');
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.sm),
          child: lot.logoUrl == null
              ? Container(
                  width: Layout.minTouch,
                  height: Layout.minTouch,
                  color: scheme.primaryContainer,
                  child: Icon(
                    Icons.local_parking_rounded,
                    color: scheme.onPrimaryContainer,
                  ),
                )
              : Image.network(
                  lot.logoUrl!,
                  width: Layout.minTouch,
                  height: Layout.minTouch,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(
                    width: Layout.minTouch,
                    height: Layout.minTouch,
                    color: scheme.primaryContainer,
                    child: Icon(
                      Icons.local_parking_rounded,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                lot.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (details.isNotEmpty)
                Text(
                  details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
