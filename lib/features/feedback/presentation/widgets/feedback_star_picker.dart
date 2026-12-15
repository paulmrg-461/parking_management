import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';

/// 1-5 stars as a mutually exclusive group: a screen reader hears "n stars,
/// selected" instead of five unrelated buttons.
class FeedbackStarPicker extends StatelessWidget {
  const FeedbackStarPicker({
    super.key,
    required this.rating,
    required this.onRate,
  });

  final int rating;
  final ValueChanged<int>? onRate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    return Semantics(
      container: true,
      label: l10n.feedbackRateLabel,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var value = 1; value <= 5; value++)
            MergeSemantics(
              child: Semantics(
                inMutuallyExclusiveGroup: true,
                checked: value == rating,
                child: IconButton(
                  key: Key('feedback-star-$value'),
                  tooltip: l10n.feedbackStarLabel(value),
                  onPressed: onRate == null ? null : () => onRate!(value),
                  iconSize: Space.xl + Space.xs,
                  icon: Icon(
                    value <= rating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: value <= rating
                        ? status.warning
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
