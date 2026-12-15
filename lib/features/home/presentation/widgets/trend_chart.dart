import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../../check_out/domain/entities/dashboard_trend.dart';

/// Bars scaled to the best day of the range; zero days keep a thin baseline
/// so the series stays readable.
class TrendChart extends StatelessWidget {
  /// Plot height shared with [TrendSkeleton] so loading does not shift.
  static const height = Space.xxl * 2 + Space.lg;

  const TrendChart({super.key, required this.days});

  final List<TrendDay> days;

  @override
  Widget build(BuildContext context) {
    final peak = days.fold<int>(
      0,
      (max, day) => day.revenue > max ? day.revenue : max,
    );
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: _TrendBar(
                day: days[i],
                peak: peak,
                isToday: i == days.length - 1,
              ),
            ),
        ],
      ),
    );
  }
}

class _TrendBar extends StatelessWidget {
  const _TrendBar({
    required this.day,
    required this.peak,
    required this.isToday,
  });

  final TrendDay day;
  final int peak;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = DateFormat.MMMd(l10n.localeName).format(day.date);
    final semantic = l10n.homeTrendDay(
      label,
      Formatters.money(day.revenue),
      day.entries,
      day.exits,
    );
    final ratio = peak <= 0 ? 0.0 : day.revenue / peak;
    Widget bar() {
      if (day.revenue == 0) {
        return Container(
          height: 3,
          decoration: BoxDecoration(
            color: scheme.outlineVariant,
            borderRadius: BorderRadius.circular(Radii.sm),
          ),
        );
      }
      return FractionallySizedBox(
        heightFactor: ratio.clamp(0.08, 1.0),
        child: Container(
          decoration: BoxDecoration(
            color: isToday ? scheme.tertiary : scheme.primary,
            borderRadius: BorderRadius.circular(Radii.sm),
          ),
        ),
      );
    }

    return Tooltip(
      message: semantic,
      child: Semantics(
        label: semantic,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.xs / 2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Expanded(
                child: Align(alignment: Alignment.bottomCenter, child: bar()),
              ),
              const SizedBox(height: Space.xs),
              Text(
                DateFormat.d(l10n.localeName).format(day.date),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isToday ? scheme.onSurface : scheme.onSurfaceVariant,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder with the same geometry as the chart while the dashboard loads.
class TrendSkeleton extends StatelessWidget {
  const TrendSkeleton({super.key});

  static const _heights = [0.4, 0.7, 0.55, 0.9, 0.35, 0.8, 0.6];

  @override
  Widget build(BuildContext context) {
    return SkeletonPulse(
      child: SizedBox(
        height: TrendChart.height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final factor in _heights)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.xs / 2,
                    vertical: Space.xs,
                  ),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: factor,
                      child: const SkeletonBox(height: double.infinity),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
