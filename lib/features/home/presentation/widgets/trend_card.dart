import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../check_out/domain/entities/dashboard_trend.dart';
import '../../application/dashboard_cubit.dart';
import '../../../lots/presentation/lot_role_context.dart';
import '../../../../core/widgets/icon_tile.dart';
import 'metric_stat.dart';
import 'quiet_note.dart';
import 'trend_chart.dart';

/// Seven-day activity for the site: one bar per business day, the weekly
/// totals below and (for admins) a shortcut to the full reports screen.
/// Operators see it too: it is a summary, not an admin-only report.
class TrendCard extends StatelessWidget {
  const TrendCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return BlocBuilder<DashboardCubit, DashboardState>(
      buildWhen: (previous, current) =>
          previous is! DashboardLoaded ||
          current is! DashboardLoaded ||
          previous.trend != current.trend,
      builder: (context, state) {
        final loading = state is DashboardLoading;
        final failed = state is DashboardFailure;
        final trend = state is DashboardLoaded
            ? state.trend
            : DashboardTrend.empty;
        final current = trend.latest(7);
        final previous = trend.window(7, skip: 7);
        final quiet =
            state is DashboardLoaded && !current.any((day) => day.hasMovement);
        final previousTotal = trend.revenueOf(previous);
        final currentTotal = trend.revenueOf(current);
        final comparable =
            previous.length == current.length &&
            current.isNotEmpty &&
            previousTotal > 0;
        final delta = comparable
            ? ((currentTotal - previousTotal) * 100 / previousTotal).round()
            : null;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconTile(icon: Icons.show_chart),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l10n.homeTrend, style: textTheme.titleSmall),
                          Text(
                            current.isEmpty
                                ? l10n.homeTrendHint
                                : _rangeLabel(context, current),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (context.readLotAdmin())
                      AppIconButton(
                        icon: Icons.open_in_new,
                        tooltip: l10n.homeTrendOpenReports,
                        onPressed: () => context.go('/reports'),
                      ),
                  ],
                ),
                const SizedBox(height: Space.md),
                if (loading)
                  const TrendSkeleton()
                else if (failed)
                  QuietNote(message: l10n.homeTrendUnavailable)
                else if (quiet)
                  QuietNote(message: l10n.homeTrendEmpty)
                else ...[
                  TrendChart(days: current),
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.lg,
                    runSpacing: Space.xs,
                    children: [
                      MetricStat(
                        label: l10n.homeTrendTotal,
                        value: Formatters.money(currentTotal),
                      ),
                      MetricStat(
                        label: l10n.homeTrendEntries,
                        value: '${_sum(current, (day) => day.entries)}',
                      ),
                      MetricStat(
                        label: l10n.homeTrendExits,
                        value: '${_sum(current, (day) => day.exits)}',
                      ),
                    ],
                  ),
                  if (delta != null) ...[
                    const SizedBox(height: Space.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: StatusChip(
                        label: delta == 0
                            ? l10n.homeTrendFlat
                            : l10n.homeTrendVsPrevious(_signedPercent(delta)),
                        tone: switch (delta) {
                          > 0 => StatusTone.success,
                          < 0 => StatusTone.warning,
                          _ => StatusTone.neutral,
                        },
                        icon: switch (delta) {
                          > 0 => Icons.trending_up,
                          < 0 => Icons.trending_down,
                          _ => Icons.trending_flat,
                        },
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  static int _sum(List<TrendDay> days, int Function(TrendDay) value) =>
      days.fold<int>(0, (total, day) => total + value(day));

  static String _signedPercent(int percent) =>
      percent > 0 ? '+$percent %' : '$percent %';

  static String _rangeLabel(BuildContext context, List<TrendDay> days) {
    final format = DateFormat.MMMd(context.l10n.localeName);
    return context.l10n.homeTrendRange(
      format.format(days.first.date),
      format.format(days.last.date),
    );
  }
}
