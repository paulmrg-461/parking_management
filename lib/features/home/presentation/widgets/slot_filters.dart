import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import 'slot_board_helpers.dart';
import 'slot_filter.dart';
import 'slot_filter_chip.dart';

class SlotFilters extends StatelessWidget {
  const SlotFilters({
    super.key,
    required this.board,
    required this.selected,
    required this.onSelected,
  });

  final SlotBoard board;
  final SlotFilter selected;
  final ValueChanged<SlotFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: Space.xs,
      runSpacing: Space.xs,
      children: [
        SlotFilterChip(
          icon: Icons.apps,
          label: l10n.slotBoardAll,
          selected: selected == SlotFilter.all,
          onSelected: () => onSelected(SlotFilter.all),
        ),
        if (slotCapacityOf(board, SlotGroup.car) > 0 ||
            board.sessionsIn(SlotGroup.car).isNotEmpty)
          SlotFilterChip(
            icon: Icons.directions_car,
            label: l10n.slotBoardCars,
            selected: selected == SlotFilter.car,
            onSelected: () => onSelected(SlotFilter.car),
          ),
        if (slotCapacityOf(board, SlotGroup.moto) > 0 ||
            board.sessionsIn(SlotGroup.moto).isNotEmpty)
          SlotFilterChip(
            icon: Icons.two_wheeler,
            label: l10n.slotBoardMotos,
            selected: selected == SlotFilter.moto,
            onSelected: () => onSelected(SlotFilter.moto),
          ),
        if (board.holds.isNotEmpty)
          SlotFilterChip(
            icon: Icons.event_available,
            label: l10n.slotBoardHolds,
            selected: selected == SlotFilter.holds,
            onSelected: () => onSelected(SlotFilter.holds),
          ),
      ],
    );
  }
}
