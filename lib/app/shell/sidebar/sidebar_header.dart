import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';

/// Logo inside a tonal tile so the brand reads as an app mark, not a photo.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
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
        border: Border.all(color: scheme.primary.withValues(alpha: 0.22)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.sm),
        child: Image.asset(
          'assets/branding/logo.png',
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Icon(
            Icons.local_parking_rounded,
            size: size * 0.58,
            color: scheme.onPrimaryContainer,
          ),
        ),
      ),
    );
  }
}

class StatusDot extends StatelessWidget {
  const StatusDot({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: Layout.statusDot,
    height: Layout.statusDot,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// Small square button that expands/collapses the rail.
class CollapseButton extends StatelessWidget {
  const CollapseButton({
    super.key,
    required this.collapsed,
    required this.tooltip,
    required this.onPressed,
  });

  final bool collapsed;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        foregroundColor: scheme.onSurfaceVariant,
        minimumSize: const Size(Layout.minTouch, Layout.minTouch),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
      ),
      icon: AnimatedRotation(
        turns: collapsed ? 0.5 : 0,
        duration: Motion.short,
        child: Icon(collapsed ? Icons.chevron_right : Icons.chevron_left),
      ),
    );
  }
}
