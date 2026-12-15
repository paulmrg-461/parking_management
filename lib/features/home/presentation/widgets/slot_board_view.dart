import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../bay_sensors/domain/entities/bay_occupancy.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import '../../../lots/presentation/lot_role_context.dart';
import 'empty_board.dart';
import 'holds_strip.dart';
import 'slot_board_helpers.dart';
import 'slot_filter.dart';
import 'slot_filters.dart';
import 'slot_group_section.dart';
import 'spot_map.dart';

class SlotBoardView extends StatelessWidget {
  const SlotBoardView({
    super.key,
    required this.board,
    required this.filter,
    required this.onFilter,
    this.reservations,
    this.occupancy,
  });

  final SlotBoard board;
  final SlotFilter filter;
  final ValueChanged<SlotFilter> onFilter;
  final ReservationRepository? reservations;
  final BayOccupancy? occupancy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (board.isEmpty) {
      return EmptyBoard(configure: context.readLotAdmin());
    }
    final free = board.carCapacity > 0 || board.motoCapacity > 0
        ? slotFree(board, SlotGroup.car) + slotFree(board, SlotGroup.moto)
        : 0;
    final groups = [
      for (final group in SlotGroup.values)
        if (_showsGroup(group)) group,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.grid_view_rounded, size: 20),
                const SizedBox(width: Space.xs),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.slotBoardTitle,
                      style: slotTitleStyle(context),
                    ),
                  ),
                ),
                if (board.carCapacity > 0 || board.motoCapacity > 0)
                  StatusChip(
                    label: l10n.slotBoardFree(free),
                    tone: StatusTone.success,
                  ),
              ],
            ),
            const SizedBox(height: Space.sm),
            SlotFilters(board: board, selected: filter, onSelected: onFilter),
            if (filter == SlotFilter.holds) ...[
              if (board.holds.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.md),
                  child: Text(
                    l10n.slotBoardNoHolds,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              else
                HoldsStrip(board: board, reservations: reservations),
            ] else if (board.hasMap) ...[
              SpotMap(
                board: board,
                filter: filter,
                reservations: reservations,
                occupancy: occupancy,
              ),
              if (board.holds.isNotEmpty)
                HoldsStrip(board: board, reservations: reservations),
              if (board.unassignedSessions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Text(
                    board.unassignedSessions.length == 1
                        ? l10n.slotNoSpotAssignedOne
                        : l10n.slotNoSpotAssigned(
                            board.unassignedSessions.length,
                          ),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
            ] else
              for (final group in groups)
                SlotGroupSection(
                  board: board,
                  group: group,
                  onlyHolds: false,
                  reservations: reservations,
                ),
          ],
        ),
      ),
    );
  }

  /// Filters are inclusive: the hold filter still needs some content, while
  /// the vehicle filters only show their own group.
  bool _showsGroup(SlotGroup group) {
    final hasSession = board.sessionsIn(group).isNotEmpty;
    final hasHold = board.holdsIn(group).isNotEmpty;
    return switch (filter) {
          SlotFilter.all => true,
          SlotFilter.car => group == SlotGroup.car,
          SlotFilter.moto => group == SlotGroup.moto,
          SlotFilter.holds => hasHold,
        } &&
        (hasSession || hasHold || slotCapacityOf(board, group) > 0);
  }
}
