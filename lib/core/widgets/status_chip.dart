import 'package:flutter/material.dart';

import '../theme/status_colors.dart';
import '../theme/tokens.dart';

enum StatusTone { success, warning, pending, neutral }

/// Compact filled status pill. Foreground/background pairs come from
/// [StatusColors], which guarantee ≥ 4.5:1 for every tone.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
  });

  final String label;
  final StatusTone tone;
  final IconData? icon;

  ({Color background, Color foreground}) _colors(BuildContext context) {
    final status = StatusColors.of(context);
    final scheme = Theme.of(context).colorScheme;
    return switch (tone) {
      StatusTone.success => (
        background: status.success,
        foreground: status.onSuccess,
      ),
      StatusTone.warning => (
        background: status.warning,
        foreground: status.onWarning,
      ),
      StatusTone.pending => (
        background: status.pending,
        foreground: status.onPending,
      ),
      StatusTone.neutral => (
        background: scheme.surfaceContainerHigh,
        foreground: scheme.onSurfaceVariant,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = _colors(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.xs,
      ),
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: colors.foreground),
            const SizedBox(width: Space.xs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
