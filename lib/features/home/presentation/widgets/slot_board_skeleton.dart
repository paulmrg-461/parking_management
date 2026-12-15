import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../../spots/presentation/widgets/spot_cell_view.dart';

/// Placeholder with the geometry of the board (title + a grid of cells) so the
/// first paint does not shift. Pulses with the shared controller, static under
/// reduce-motion.
class SlotBoardSkeleton extends StatelessWidget {
  const SlotBoardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: SkeletonPulse(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SkeletonBox(width: 140),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (var i = 0; i < 12; i++)
                    const SkeletonBox(
                      width: SpotCellView.cellSize,
                      height: SpotCellView.cellSize,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
