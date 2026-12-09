import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';

/// Overlays a warning mark on the top corner of a bay cell whose car has been
/// inside beyond the usual day. The state is also in the cell's semantics and
/// tooltip, so it never depends on the colour of the mark.
class LongStayBadge extends StatelessWidget {
  const LongStayBadge({super.key, required this.show, required this.child});

  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!show) {
      return child;
    }
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          top: Space.xs / 2,
          end: Space.xs / 2,
          child: ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                size: Space.md,
                color: scheme.error,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
