import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';

/// One vehicle group of the capacity card: used / usable spaces, a bar and the
/// maintenance / reserved notes. A full group adds the word "Full" so the
/// state never depends on colour alone.
class CapacityRow extends StatelessWidget {
  const CapacityRow({
    super.key,
    required this.icon,
    required this.label,
    required this.open,
    required this.capacity,
    required this.available,
    required this.full,
    this.reserved = 0,
    this.outOfService = 0,
  });

  final IconData icon;
  final String label;
  final int open;
  final int reserved;

  /// Configured spaces (`0` = no limit) and how many of them are usable.
  final int capacity;
  final int available;
  final int outOfService;
  final bool full;

  bool get _limited => capacity > 0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Line(icon: icon, label: label, count: _count(context), full: full),
          if (_limited) ...[
            const SizedBox(height: Space.xs),
            LinearProgressIndicator(
              value: available <= 0 ? 1 : (open / available).clamp(0, 1),
              color: full ? scheme.error : null,
              minHeight: Space.sm - Space.xs / 2,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
          ],
          if (outOfService > 0)
            _Note(text: context.l10n.capacityOutOfService(outOfService)),
          if (reserved > 0)
            _Note(text: context.l10n.homeReservedCount(reserved)),
        ],
      ),
    );
  }

  String _count(BuildContext context) {
    final l10n = context.l10n;
    if (!_limited) {
      return '$open · ${l10n.homeNoLimit}';
    }
    final base = '$open / $available';
    return full ? '$base · ${l10n.homeFull}' : base;
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.label,
    required this.count,
    required this.full,
  });

  final IconData icon;
  final String label;
  final String count;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Icon(icon, size: Space.md, color: scheme.onSurfaceVariant),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: Space.xs),
        Flexible(
          child: Text(
            count,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: theme.textTheme.labelLarge?.copyWith(
              color: full ? scheme.error : scheme.onSurfaceVariant,
              fontWeight: full ? FontWeight.w700 : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs / 2),
      child: Text(
        text,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
