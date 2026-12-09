import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';

/// Movement timeline: a dot per session joined by a rail, so the visit history
/// reads chronologically instead of as a plain stack of cards.
class HistoryTimelineEntry extends StatelessWidget {
  const HistoryTimelineEntry({
    super.key,
    required this.open,
    required this.last,
    required this.child,
  });

  final bool open;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                const SizedBox(height: Space.md),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: open ? scheme.tertiary : scheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.surface, width: 2),
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: scheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
