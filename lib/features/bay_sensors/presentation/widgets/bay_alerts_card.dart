import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/state/submission.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../../core/widgets/submission_feedback.dart';
import '../../application/bay_occupancy_cubit.dart';
import '../../domain/entities/bay_occupancy.dart';

/// Dashboard card that lists the bays where the sensor disagrees with the
/// system. Advisory: dismissing a row hides the alert, it never touches a
/// session, the capacity or the sensor mapping.
class BayAlertsCard extends StatefulWidget {
  const BayAlertsCard({super.key});

  @override
  State<BayAlertsCard> createState() => _BayAlertsCardState();
}

class _BayAlertsCardState extends State<BayAlertsCard> {
  /// Null when the page runs without the sensor layer (isolated tests, or a
  /// build where the module is not registered): the card draws nothing.
  BayOccupancyCubit? _cubit;

  @override
  void initState() {
    super.initState();
    try {
      _cubit = context.read<BayOccupancyCubit>();
    } on ProviderNotFoundException {
      _cubit = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _cubit;
    if (cubit == null) {
      return const SizedBox.shrink();
    }
    return BlocConsumer<BayOccupancyCubit, BayOccupancyState>(
      bloc: cubit,
      listenWhen: (_, current) => switch (current) {
        BayOccupancyLoaded(:final submission) => submission is SubmissionFailed,
        BayOccupancyEmpty(:final submission) => submission is SubmissionFailed,
        _ => false,
      },
      listener: (context, state) {
        final submission = switch (state) {
          BayOccupancyLoaded(:final submission) => submission,
          BayOccupancyEmpty(:final submission) => submission,
          _ => const SubmissionIdle(),
        };
        if (submission is SubmissionFailed) {
          showErrorSnack(
            context,
            context.l10n.errorText(submission.message, submission.failure),
          );
        }
      },
      builder: (context, state) => switch (state) {
        BayOccupancyLoaded(:final occupancy) =>
          occupancy.mismatches.isEmpty
              ? const SizedBox.shrink()
              : _AlertsView(
                  occupancy: occupancy,
                  onDismiss: (mismatch) =>
                      context.read<BayOccupancyCubit>().dismiss(mismatch.id),
                ),
        BayOccupancyFailure() => const SizedBox.shrink(),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

class _AlertsView extends StatelessWidget {
  const _AlertsView({required this.occupancy, required this.onDismiss});

  final BayOccupancy occupancy;
  final ValueChanged<BayMismatch> onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final status = StatusColors.of(context);
    return Card(
      key: const Key('bay_alerts_card'),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.sensors_off_outlined,
                  size: 20,
                  color: status.warning,
                ),
                const SizedBox(width: Space.xs),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.bayAlertsTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
                StatusChip(
                  label: '${occupancy.mismatches.length}',
                  tone: StatusTone.warning,
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(l10n.bayAlertsHint, style: theme.textTheme.bodySmall),
            const SizedBox(height: Space.sm),
            for (final mismatch in occupancy.mismatches)
              _MismatchRow(
                mismatch: mismatch,
                onDismiss: () => onDismiss(mismatch),
              ),
          ],
        ),
      ),
    );
  }
}

class _MismatchRow extends StatelessWidget {
  const _MismatchRow({required this.mismatch, required this.onDismiss});

  final BayMismatch mismatch;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final detail = switch (mismatch.kind) {
      BayMismatchKind.occupiedUnassigned => l10n.bayAlertOccupiedUnassigned,
      BayMismatchKind.assignedEmpty => l10n.bayAlertAssignedEmpty,
      BayMismatchKind.occupiedOutOfService => l10n.bayAlertOutOfService,
    };
    final plate = mismatch.plate;
    return Padding(
      key: Key('bay_mismatch_${mismatch.id}'),
      padding: const EdgeInsets.only(bottom: Space.xs),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${mismatch.code} · $detail',
                  style: theme.textTheme.bodyMedium,
                ),
                Text(
                  plate ?? elapsedLabel(l10n, mismatch.openedAt),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('bay_mismatch_dismiss_${mismatch.id}'),
            tooltip: l10n.bayAlertDismiss,
            icon: const Icon(Icons.close),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// Loading placeholder for the alerts card: same geometry as the loaded card.
class BayAlertsSkeleton extends StatelessWidget {
  const BayAlertsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const SkeletonPulse(
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 160, height: 20),
              SizedBox(height: Space.sm),
              SkeletonBox(width: 220),
              SizedBox(height: Space.sm),
              SkeletonBox(width: 180),
            ],
          ),
        ),
      ),
    );
  }
}
