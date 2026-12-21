import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// Tinted tile used as the leading icon of headers and KPI cards.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.size = defaultSize,
    this.iconSize = 20,
  });

  final IconData icon;
  final double size;
  final double iconSize;

  /// Tile side: 4.5 steps of the 8 pt grid, sized for a title row.
  static const defaultSize = Space.xl + Space.xs;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.md),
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
        border: Border.all(color: scheme.primary.withValues(alpha: 0.12)),
      ),
      child: Icon(
        icon,
        size: iconSize,
        color: scheme.onPrimaryContainer,
      ),
    );
  }
}
