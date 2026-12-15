import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';

/// Tinted circle used as the leading icon of the home KPI cards.
class KpiIcon extends StatelessWidget {
  const KpiIcon({super.key, required this.icon});

  final IconData icon;

  /// Circle diameter: 4.5 steps of the 8 pt grid, sized for the title row.
  static const diameter = Space.xl + Space.xs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: diameter,
      height: diameter,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.md),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer,
            Color.lerp(scheme.primaryContainer, scheme.secondaryContainer, 0.6)!,
          ],
        ),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.12)),
      ),
      child: Icon(
        icon,
        size: Space.md + Space.xs,
        color: scheme.onPrimaryContainer,
      ),
    );
  }
}
