import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import '../../application/dashboard_cubit.dart';
import 'slot_board_helpers.dart';
import 'slot_board_skeleton.dart';
import 'slot_board_view.dart';
import 'slot_filter.dart';

export 'slot_filter.dart';

/// Visual board of the site's spaces: free cells, occupied vehicles (plate and
/// elapsed time) and active holds. Tapping a cell opens its details with the
/// live fare and a direct check-out.
class SlotBoardCard extends StatefulWidget {
  const SlotBoardCard({super.key, this.reservations});

  /// Lets an admin release a hold from the board. Optional in tests.
  final ReservationRepository? reservations;

  @override
  State<SlotBoardCard> createState() => _SlotBoardCardState();
}

class _SlotBoardCardState extends State<SlotBoardCard> {
  SlotFilter _filter = SlotFilter.all;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<DashboardCubit, DashboardState>(
      buildWhen: (previous, current) =>
          previous is! DashboardLoaded ||
          current is! DashboardLoaded ||
          previous.slotBoard != current.slotBoard,
      builder: (context, state) => switch (state) {
        DashboardLoaded(:final slotBoard) => SlotBoardView(
          board: slotBoard,
          filter: _filter,
          onFilter: (filter) => setState(() => _filter = filter),
          reservations: widget.reservations,
          occupancy: slotSensorLayer(context),
        ),
        DashboardFailure(:final failure) => Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.slotBoardTitle, style: slotTitleStyle(context)),
                const SizedBox(height: Space.sm),
                ErrorState(
                  message: l10n.failure(failure),
                  onRetry: context.read<DashboardCubit>().load,
                ),
              ],
            ),
          ),
        ),
        _ => const SlotBoardSkeleton(),
      },
    );
  }
}
