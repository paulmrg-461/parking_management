import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../../check_out/domain/entities/occupancy_forecast.dart';

class ForecastBars extends StatelessWidget {
  const ForecastBars({super.key, required this.group});

  final ForecastGroup group;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    final capacity = group.capacity <= 0 ? 1 : group.capacity;
    return SizedBox(
      height: Layout.chartHeightSm,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var index = 0; index < group.hours.length; index++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.xs / 4),
                child: Semantics(
                  label: l10n.homeForecastBarSemantics(
                    group.hours[index].hour,
                    group.hours[index].expected,
                    capacity,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor:
                                (group.hours[index].expected / capacity).clamp(
                                  0.04,
                                  1.0,
                                ),
                            child: Container(
                              key: Key(
                                'forecast-bar-${group.hours[index].hour}',
                              ),
                              decoration: BoxDecoration(
                                color: switch (group.hours[index].level) {
                                  ForecastLevel.full => scheme.error,
                                  ForecastLevel.busy => status.warning,
                                  ForecastLevel.free => scheme.primary,
                                },
                                borderRadius: BorderRadius.circular(Radii.sm),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (index % 3 == 0)
                        Text(
                          '${group.hours[index].hour}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class ForecastSkeleton extends StatelessWidget {
  const ForecastSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const SkeletonPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBox(width: 180, height: Space.md - Space.xs),
          SizedBox(height: Space.sm),
          SkeletonBox(width: 240, height: Space.md - Space.xs),
          SizedBox(height: Space.md),
          SkeletonBox(height: Space.xxl + Space.md),
        ],
      ),
    );
  }
}
