import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../application/check_in_cubit.dart';

/// Live context above the form: how many vehicles are inside and how many
/// reservations are waiting, without leaving the check-in flow.
class SessionPulse extends StatelessWidget {
  const SessionPulse({super.key, required this.holds});

  final int holds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<CheckInCubit, CheckInState>(
      buildWhen: (previous, current) =>
          previous.sessions.length != current.sessions.length,
      builder: (context, state) => Wrap(
        spacing: Space.sm,
        runSpacing: Space.xs,
        children: [
          StatusChip(
            label: l10n.parkedCount(state.sessions.length),
            tone: state.sessions.isEmpty
                ? StatusTone.neutral
                : StatusTone.success,
            icon: Icons.local_parking_outlined,
          ),
          if (holds > 0)
            StatusChip(
              label: l10n.reservationsCount(holds),
              tone: StatusTone.pending,
              icon: Icons.event_available_outlined,
            ),
        ],
      ),
    );
  }
}
