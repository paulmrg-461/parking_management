import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../spots/presentation/widgets/spot_cell_view.dart';

class EmptySpotCell extends StatelessWidget {
  const EmptySpotCell({super.key, this.size = SpotCellView.cellSize});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
    );
  }
}
