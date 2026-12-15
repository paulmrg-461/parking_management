import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/theme/tokens.dart';
import '../../application/check_in_cubit.dart';
import '../../application/vehicle_lookup_cubit.dart';
import 'check_in_helpers.dart';

/// Whether the entry can be submitted. Blocked while the plate is already
/// inside (that car must be charged first; the server would reject a second
/// open session anyway), while the lookup runs, and until an unknown plate
/// has a category.
bool canSubmitCheckIn({
  required CheckInState state,
  required VehicleLookupState lookup,
  required String plate,
  required int? categoryId,
}) {
  if (state.submission.isInProgress || lookup is VehicleLookupLoading) {
    return false;
  }
  if (openSessionIn(state.sessions, plate) != null) {
    return false;
  }
  return lookup is! VehicleLookupNotFound || categoryId != null;
}

/// Sticky action bar: the submit stays reachable however long the form is.
/// While the device is offline it says the entry will be queued.
class CheckInSubmitBar extends StatelessWidget {
  const CheckInSubmitBar({
    super.key,
    required this.plate,
    required this.categoryId,
    required this.onSubmit,
  });

  final String plate;
  final int? categoryId;
  final ValueChanged<VehicleLookupState> onSubmit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(
          top: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.sm,
            Space.md,
            Space.md,
          ),
          child: BlocBuilder<VehicleLookupCubit, VehicleLookupState>(
            builder: (context, lookup) =>
                BlocBuilder<CheckInCubit, CheckInState>(
                  buildWhen: (previous, current) =>
                      previous.submission.isInProgress !=
                          current.submission.isInProgress ||
                      previous.sessions != current.sessions,
                  builder: (context, state) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!_online(context)) const _OfflineHint(),
                      _button(context, state, lookup),
                    ],
                  ),
                ),
          ),
        ),
      ),
    );
  }

  bool _online(BuildContext context) {
    try {
      return context.watch<ConnectivityCubit>().state;
    } on ProviderNotFoundException {
      return true;
    }
  }

  Widget _button(
    BuildContext context,
    CheckInState state,
    VehicleLookupState lookup,
  ) {
    final submitting = state.submission.isInProgress;
    final enabled = canSubmitCheckIn(
      state: state,
      lookup: lookup,
      plate: plate,
      categoryId: categoryId,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Layout.primaryAction),
      child: FilledButton.icon(
        key: const Key('check_in_submit'),
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(Layout.primaryAction),
          textStyle: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        onPressed: enabled ? () => onSubmit(lookup) : null,
        icon: submitting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.login),
        label: Text(context.l10n.checkInSubmit),
      ),
    );
  }
}

class _OfflineHint extends StatelessWidget {
  const _OfflineHint();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.sm),
      child: Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                context.l10n.checkInOfflineHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
