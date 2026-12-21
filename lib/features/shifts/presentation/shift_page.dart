import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/network/connectivity_cubit.dart';
import '../../../core/state/submission.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../application/shift_cubit.dart';
import 'widgets/shift_cards.dart';

export 'widgets/shift_export.dart' show exportShiftPdf;

class ShiftPage extends StatefulWidget {
  const ShiftPage({super.key, required this.isAdmin});

  final bool isAdmin;

  @override
  State<ShiftPage> createState() => _ShiftPageState();
}

class _ShiftPageState extends State<ShiftPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final cubit = context.read<ShiftCubit>();
      if (cubit.state.status == ShiftStatus.initial) {
        unawaited(cubit.load(admin: widget.isAdmin));
      }
    });
  }

  /// Cash actions are silent otherwise; confirm them in text and to screen
  /// readers so the operator knows the shift really changed.
  void _confirmSuccess(BuildContext context, ShiftAction? action) {
    final l10n = context.l10n;
    final message = switch (action) {
      ShiftAction.opened => l10n.shiftOpenedDone,
      ShiftAction.closed => l10n.shiftClosedDone,
      ShiftAction.movement => l10n.shiftMovementDone,
      ShiftAction.adjusted => l10n.shiftAdjustedDone,
      null => null,
    };
    if (message == null) {
      return;
    }
    unawaited(SemanticsService.announce(message, Directionality.of(context)));
    showInfoSnack(context, message);
  }

  bool _online(BuildContext context) {
    try {
      return context.watch<ConnectivityCubit>().state;
    } on ProviderNotFoundException {
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final online = _online(context);
    return BlocListener<ShiftCubit, ShiftState>(
      listenWhen: (previous, current) =>
          submissionJustFailed(previous.submission, current.submission) ||
          submissionJustSucceeded(previous.submission, current.submission),
      listener: (context, state) {
        switch (state.submission) {
          case SubmissionFailed(:final message, :final failure):
            showErrorSnack(context, l10n.errorText(message, failure));
          case SubmissionSucceeded():
            _confirmSuccess(context, state.lastAction);
          default:
            break;
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.shiftTitle),
          actions: [
            IconButton(
              tooltip: l10n.actionRetry,
              onPressed: () =>
                  context.read<ShiftCubit>().load(admin: widget.isAdmin),
              icon: const Icon(Icons.refresh),
            ),
            const EmergencyAction(),
          ],
        ),
        body: BlocBuilder<ShiftCubit, ShiftState>(
          builder: (context, state) => switch (state.status) {
            ShiftStatus.initial ||
            ShiftStatus.loading => const SkeletonCardList(itemCount: 3),
            ShiftStatus.failure => ErrorState(
              message: state.error == null
                  ? l10n.errorUnknown
                  : l10n.failure(state.error!),
              onRetry: () =>
                  context.read<ShiftCubit>().load(admin: widget.isAdmin),
            ),
            ShiftStatus.loaded => _Content(
              state: state,
              isAdmin: widget.isAdmin,
              online: online,
            ),
          },
        ),
      ),
    );
  }
}

class _Content extends StatefulWidget {
  const _Content({
    required this.state,
    required this.isAdmin,
    required this.online,
  });

  final ShiftState state;
  final bool isAdmin;
  final bool online;

  @override
  State<_Content> createState() => _ContentState();
}

class _ContentState extends State<_Content> {
  final _openShiftKey = GlobalKey();

  ShiftState get state => widget.state;
  bool get isAdmin => widget.isAdmin;
  bool get online => widget.online;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = state.current;
    return RefreshIndicator(
      onRefresh: () => context.read<ShiftCubit>().load(admin: isAdmin),
      child: ListView(
        padding: const EdgeInsets.all(Space.md),
        children: [
          if (!online) const _OfflineNotice(),
          if (current != null)
            OpenShiftCard(shift: current, online: online)
          else ...[
            OpenShiftForm(key: _openShiftKey, online: online),
            if (state.lastClosed != null) ...[
              const SizedBox(height: Space.lg),
              ClosedShiftCard(shift: state.lastClosed!),
            ],
          ],
          if (isAdmin) ...[
            const SizedBox(height: Space.xl),
            SectionHeader(
              icon: Icons.receipt_long_outlined,
              title: l10n.shiftHistory,
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (state.historyFrom != null || state.historyTo != null)
                    TextButton(
                      onPressed: () => context.read<ShiftCubit>().load(
                        admin: true,
                        clearHistoryRange: true,
                      ),
                      child: Text(l10n.shiftHistoryClearFilter),
                    ),
                  IconButton(
                    tooltip: l10n.shiftHistoryFilter,
                    onPressed: () => _pickHistoryRange(context, state),
                    icon: const Icon(Icons.date_range),
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.sm),
            if (state.history.isEmpty)
              SizedBox(
                height: 260,
                child: EmptyState(
                  icon: Icons.point_of_sale_outlined,
                  message: l10n.shiftHistoryEmpty,
                  action: _historyAction(context, state),
                ),
              )
            else
              for (final shift in state.history) HistoryTile(shift: shift),
          ],
        ],
      ),
    );
  }

  /// Explicit next action of the empty history: clear an active date filter,
  /// jump to the open-shift form, or pick a range when a shift is already open.
  Widget? _historyAction(BuildContext context, ShiftState state) {
    final l10n = context.l10n;
    if (state.historyFrom != null || state.historyTo != null) {
      return FilledButton.tonalIcon(
        key: const Key('shift_history_clear_filter'),
        onPressed: () => context.read<ShiftCubit>().load(
          admin: true,
          clearHistoryRange: true,
        ),
        icon: const Icon(Icons.filter_alt_off_outlined),
        label: Text(l10n.shiftHistoryClearFilter),
      );
    }
    if (state.current == null) {
      return FilledButton.icon(
        key: const Key('shift_history_open_shift'),
        onPressed: online ? _focusOpenShift : null,
        icon: const Icon(Icons.lock_open),
        label: Text(l10n.shiftOpen),
      );
    }
    return OutlinedButton.icon(
      key: const Key('shift_history_pick_range'),
      onPressed: () => _pickHistoryRange(context, state),
      icon: const Icon(Icons.date_range),
      label: Text(l10n.shiftHistoryFilter),
    );
  }

  void _focusOpenShift() {
    final target = _openShiftKey.currentContext;
    if (target == null) {
      return;
    }
    unawaited(
      Scrollable.ensureVisible(
        target,
        duration: Motion.short,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  Future<void> _pickHistoryRange(BuildContext context, ShiftState state) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: state.historyFrom == null || state.historyTo == null
          ? null
          : DateTimeRange(start: state.historyFrom!, end: state.historyTo!),
    );
    if (picked != null && context.mounted) {
      await context.read<ShiftCubit>().load(
        admin: true,
        historyFrom: picked.start,
        historyTo: picked.end,
      );
    }
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Row(
          children: [
            Icon(Icons.cloud_off, color: scheme.onErrorContainer),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                context.l10n.shiftOffline,
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
