import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../check_out/domain/entities/capacity_snapshot.dart';
import '../../application/dashboard_cubit.dart';
import 'kpi_header.dart';

/// Occupancy KPI: the number, the configured spots and a bar. Failures stay
/// inline (with a retry) so the actions keep working offline.
class OccupancyCard extends StatelessWidget {
  const OccupancyCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KpiHeader(
              icon: Icons.local_parking_rounded,
              title: context.l10n.homeOccupancy,
              trailing: AppIconButton(
                icon: Icons.refresh,
                tooltip: context.l10n.homeRefreshTooltip,
                onPressed: context.read<DashboardCubit>().load,
              ),
            ),
            const SizedBox(height: Space.sm),
            const _OccupancyBody(),
          ],
        ),
      ),
    );
  }
}

class _OccupancyBody extends StatelessWidget {
  const _OccupancyBody();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DashboardCubit, DashboardState>(
      builder: (context, state) => AnimatedSwitcher(
        // Reduce-motion: swap instantly.
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : Motion.short,
        child: switch (state) {
          DashboardLoading() => const LinearProgressIndicator(),
          DashboardLoaded(
            :final openSessions,
            :final totalCapacity,
            :final capacity,
          ) =>
            _OccupancySummary(
              openSessions: openSessions,
              totalCapacity: totalCapacity,
              capacity: capacity,
            ),
          DashboardFailure(:final failure) => _OccupancyFailure(
            failure: failure,
          ),
        },
      ),
    );
  }
}

/// Inline error: what happened, the localized reason and a retry button.
class _OccupancyFailure extends StatelessWidget {
  const _OccupancyFailure({required this.failure});

  final Failure failure;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.homeOccupancyUnavailable, style: textTheme.titleMedium),
        Semantics(
          liveRegion: true,
          child: Text(l10n.failure(failure), style: textTheme.bodySmall),
        ),
        const SizedBox(height: Space.xs),
        TextButton.icon(
          onPressed: context.read<DashboardCubit>().load,
          icon: const Icon(Icons.refresh),
          label: Text(l10n.actionRetry),
        ),
      ],
    );
  }
}

/// Big occupancy number. When the site configured group spaces (cars+pickups,
/// motorcycles) the number counts those real spots only; trucks and buses are
/// not limited and stay out of the fraction.
class _OccupancySummary extends StatelessWidget {
  const _OccupancySummary({
    required this.openSessions,
    required this.totalCapacity,
    required this.capacity,
  });

  final int openSessions;
  final int totalCapacity;
  final CapacitySnapshot capacity;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    var occupied = 0;
    var places = 0;
    var outOfService = 0;
    if (capacity.carCapacity > 0) {
      occupied += capacity.carOpen;
      places += capacity.carAvailable;
      outOfService += capacity.carOutOfService;
    }
    if (capacity.motoCapacity > 0) {
      occupied += capacity.motoOpen;
      places += capacity.motoAvailable;
      outOfService += capacity.motoOutOfService;
    }
    final hasGroups = capacity.carCapacity > 0 || capacity.motoCapacity > 0;
    final open = hasGroups ? occupied : openSessions;
    final total = hasGroups ? places : totalCapacity;
    final full = hasGroups
        ? total == 0 || occupied >= total
        : total > 0 && open >= total;
    final fraction = total > 0 ? (open / total).clamp(0.0, 1.0) : 0.0;
    return MergeSemantics(
      child: Row(
        key: const ValueKey('loaded'),
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Large text settings shrink the big figure instead of
                // overflowing next to the radial gauge.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        total > 0 ? '$open / $total' : '$open',
                        style: textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (full) ...[
                        const SizedBox(width: Space.sm),
                        StatusChip(
                          label: l10n.homeFull,
                          tone: StatusTone.warning,
                        ),
                      ],
                    ],
                  ),
                ),
                if (total > 0) ...[
                  const SizedBox(height: Space.sm),
                  _OccupancyBar(fraction: fraction),
                ],
                if (outOfService > 0) ...[
                  const SizedBox(height: Space.xs),
                  Text(
                    l10n.capacityOutOfService(outOfService),
                    style: textTheme.labelSmall?.copyWith(
                      color: textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (total > 0) ...[
            const SizedBox(width: Space.md),
            _OccupancyGauge(fraction: fraction, full: full),
          ],
        ],
      ),
    );
  }
}

/// Radial occupancy: the same fraction as the bar, readable at a glance from
/// across the cabin. The percentage is painted as text too, so the state never
/// depends on color alone.
class _OccupancyGauge extends StatelessWidget {
  const _OccupancyGauge({required this.fraction, required this.full});

  final double fraction;
  final bool full;

  static const _size = Space.xxl + Space.lg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = StatusColors.of(context);
    final color = full ? theme.colorScheme.error : status.success;
    final percent = (fraction * 100).round();
    return SizedBox(
      width: _size,
      height: _size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: _size,
            height: _size,
            child: CircularProgressIndicator(
              value: fraction,
              strokeWidth: Space.sm,
              strokeCap: StrokeCap.round,
              color: color,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
          Text(
            '$percent%',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fills the occupancy bar, animating the change unless the platform asks for
/// reduced motion.
class _OccupancyBar extends StatelessWidget {
  const _OccupancyBar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return LinearProgressIndicator(value: fraction);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: fraction),
      duration: Motion.short,
      builder: (context, value, _) => LinearProgressIndicator(value: value),
    );
  }
}
