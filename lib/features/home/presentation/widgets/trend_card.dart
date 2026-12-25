import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/icon_tile.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../check_out/domain/entities/dashboard_trend.dart';
import '../../../lots/presentation/lot_role_context.dart';
import '../../application/dashboard_cubit.dart';
import 'metric_stat.dart';
import 'quiet_note.dart';
import 'trend_chart.dart';

/// Seven-day activity for the site: one bar per business day, the weekly
/// totals below and (for admins) a shortcut to the full reports screen.
/// Operators see it too: it is a summary, not an admin-only report.
class TrendCard extends StatelessWidget {
  const TrendCard({super.key});

  @override
  Widget build(BuildContext context) => BlocBuilder<DashboardCubit, DashboardState>(
    buildWhen: (previous, current) =>
        previous is! DashboardLoaded ||
        current is! DashboardLoaded ||
        previous.trend != current.trend,
    builder: (context, state) => _TrendContent(state: state),
  );
}

class _TrendContent extends StatelessWidget {
  const _TrendContent({required this.state});

  final DashboardState state;

  @override
  Widget build(BuildContext context) {
    final data = _TrendData.of(state);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TrendHeader(current: data.current),
            const SizedBox(height: Space.md),
            _TrendBody(data: data),
          ],
        ),
      ),
    );
  }
}

class _TrendData {
  const _TrendData({
    required this.loading,
    required this.failed,
    required this.quiet,
    required this.current,
    required this.currentTotal,
    this.delta,
  });

  final bool loading;
  final bool failed;
  final bool quiet;
  final List<TrendDay> current;
  final int currentTotal;
  final int? delta;

  factory _TrendData.of(DashboardState state) {
    final trend = state is DashboardLoaded
        ? state.trend
        : DashboardTrend.empty;
    final current = trend.latest(7);
    final previous = trend.window(7, skip: 7);
    final currentTotal = trend.revenueOf(current);
    final previousTotal = trend.revenueOf(previous);
    return _TrendData(
      loading: state is DashboardLoading,
      failed: state is DashboardFailure,
      quiet: state is DashboardLoaded && !current.any((day) => day.hasMovement),
      current: current,
      currentTotal: currentTotal,
      delta: _delta(current, previous, currentTotal, previousTotal),
    );
  }

  static int? _delta(
    List<TrendDay> current,
    List<TrendDay> previous,
    int currentTotal,
    int previousTotal,
  ) {
    final comparable =
        previous.length == current.length &&
        current.isNotEmpty &&
        previousTotal > 0;
    return comparable
        ? ((currentTotal - previousTotal) * 100 / previousTotal).round()
        : null;
  }
}

class _TrendHeader extends StatelessWidget {
  const _TrendHeader({required this.current});

  final List<TrendDay> current;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        const IconTile(icon: Icons.show_chart),
        const SizedBox(width: Space.sm),
        Expanded(child: _TrendTitles(current: current)),
        if (context.readLotAdmin())
          AppIconButton(
            icon: Icons.open_in_new,
            tooltip: l10n.homeTrendOpenReports,
            onPressed: () => context.go('/reports'),
          ),
      ],
    );
  }
}

class _TrendTitles extends StatelessWidget {
  const _TrendTitles({required this.current});

  final List<TrendDay> current;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final subtitle = current.isEmpty
        ? l10n.homeTrendHint
        : _rangeLabel(context, current);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.homeTrend, style: textTheme.titleSmall),
        Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  static String _rangeLabel(BuildContext context, List<TrendDay> days) {
    final format = DateFormat.MMMd(context.l10n.localeName);
    return context.l10n.homeTrendRange(
      format.format(days.first.date),
      format.format(days.last.date),
    );
  }
}

class _TrendBody extends StatelessWidget {
  const _TrendBody({required this.data});

  final _TrendData data;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (data.loading) {
      return const TrendSkeleton();
    }
    if (data.failed) {
      return QuietNote(message: l10n.homeTrendUnavailable);
    }
    if (data.quiet) {
      return QuietNote(message: l10n.homeTrendEmpty);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TrendChart(days: data.current),
        const SizedBox(height: Space.md),
        _TrendTotals(current: data.current, total: data.currentTotal),
        _TrendFooter(delta: data.delta),
      ],
    );
  }
}

class _TrendFooter extends StatelessWidget {
  const _TrendFooter({this.delta});

  final int? delta;

  @override
  Widget build(BuildContext context) {
    final delta = this.delta;
    if (delta == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Align(
        alignment: Alignment.centerLeft,
        child: _TrendDeltaChip(delta: delta),
      ),
    );
  }
}

class _TrendTotals extends StatelessWidget {
  const _TrendTotals({required this.current, required this.total});

  final List<TrendDay> current;
  final int total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: Space.lg,
      runSpacing: Space.xs,
      children: [
        MetricStat(label: l10n.homeTrendTotal, value: Formatters.money(total)),
        MetricStat(
          label: l10n.homeTrendEntries,
          value: '${_sum(current, (day) => day.entries)}',
        ),
        MetricStat(
          label: l10n.homeTrendExits,
          value: '${_sum(current, (day) => day.exits)}',
        ),
      ],
    );
  }

  static int _sum(List<TrendDay> days, int Function(TrendDay) value) =>
      days.fold<int>(0, (total, day) => total + value(day));
}

class _TrendDeltaChip extends StatelessWidget {
  const _TrendDeltaChip({required this.delta});

  final int delta;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StatusChip(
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
    );
  }

  static String _signedPercent(int percent) =>
      percent > 0 ? '+$percent %' : '$percent %';
}
