import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/money_text.dart';
import '../../application/dashboard_cubit.dart';
import '../../../../core/widgets/kpi_header.dart';
import 'metric_stat.dart';

/// Today's revenue and traffic for the active site. Renders nothing until the
/// dashboard state is loaded (the occupancy card already shows the spinner).
class TodayCard extends StatelessWidget {
  const TodayCard({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return BlocBuilder<DashboardCubit, DashboardState>(
      buildWhen: (previous, current) =>
          previous is DashboardLoaded != current is DashboardLoaded ||
          (previous is DashboardLoaded &&
              current is DashboardLoaded &&
              previous.today != current.today),
      builder: (context, state) {
        if (state is! DashboardLoaded) {
          return const SizedBox.shrink();
        }
        final today = state.today;
        final quiet =
            today.revenue == 0 &&
            today.entries == 0 &&
            today.exits == 0 &&
            today.passRevenue == 0;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KpiHeader(icon: Icons.today_outlined, title: l10n.homeToday),
                const SizedBox(height: Space.sm),
                AnimatedSwitcher(
                  duration: Motion.short,
                  child: quiet
                      ? Text(
                          l10n.homeTodayEmpty,
                          key: const ValueKey('quiet'),
                          style: textTheme.bodyMedium,
                        )
                      : Column(
                          key: const ValueKey('data'),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            MoneyText(
                              today.revenue,
                              style: textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: Space.sm),
                            Wrap(
                              spacing: Space.lg,
                              runSpacing: Space.xs,
                              children: [
                                MetricStat(
                                  label: l10n.homeTodayEntries,
                                  value: '${today.entries}',
                                ),
                                MetricStat(
                                  label: l10n.homeTodayExits,
                                  value: '${today.exits}',
                                ),
                                MetricStat(
                                  label: l10n.homeTodayCash,
                                  value: Formatters.money(today.cashRevenue),
                                ),
                                if (today.passRevenue > 0)
                                  MetricStat(
                                    label: l10n.homeTodayPasses,
                                    value: Formatters.money(today.passRevenue),
                                  ),
                              ],
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
