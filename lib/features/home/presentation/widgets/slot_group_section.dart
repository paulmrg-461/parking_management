import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import 'slot_board_helpers.dart';
import 'slot_cells_grid.dart';

class SlotGroupSection extends StatelessWidget {
  const SlotGroupSection({
    super.key,
    required this.board,
    required this.group,
    required this.onlyHolds,
  });

  final SlotBoard board;
  final SlotGroup group;
  final bool onlyHolds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final capacity = slotCapacityOf(board, group);
    final sessions = board.sessionsIn(group);
    final holds = board.holdsIn(group);
    final free = slotFree(board, group);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.md, bottom: Space.xs),
          child: Row(
            children: [
              Icon(
                slotGroupIcon(group),
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text(
                  slotGroupLabel(l10n, group),
                  style: theme.textTheme.labelLarge,
                ),
              ),
              Text(
                capacity > 0 ? l10n.slotBoardFree(free) : '${sessions.length}',
                semanticsLabel: capacity > 0
                    ? '${slotGroupLabel(l10n, group)}: '
                          '${l10n.slotBoardFreeTotal(free, capacity)}'
                    : null,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        SlotCellsGrid(
          sessions: sessions,
          holds: holds,
          group: group,
          capacity: capacity,
          outOfService: board.outOfServiceIn(group),
          onlyHolds: onlyHolds,
        ),
      ],
    );
  }
}
