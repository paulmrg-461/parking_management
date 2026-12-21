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
        Container(
          width: Layout.minTouch,
          height: Layout.minTouch,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.primaryContainer,
                Color.lerp(
                  scheme.primaryContainer,
                  scheme.secondaryContainer,
                  0.6,
                )!,
              ],
            ),
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.14),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: lot.logoUrl == null
              ? Icon(
                  Icons.local_parking_rounded,
                  color: scheme.onPrimaryContainer,
                )
              : Image.network(
                  lot.logoUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.local_parking_rounded,
                    color: scheme.onPrimaryContainer,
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
