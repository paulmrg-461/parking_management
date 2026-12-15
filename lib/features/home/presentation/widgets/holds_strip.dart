import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import 'slot_sheets.dart';

/// Holds have no bay yet: they are promised spots, shown as a compact strip.
class HoldsStrip extends StatelessWidget {
  const HoldsStrip({super.key, required this.board, this.reservations});

  final SlotBoard board;
  final ReservationRepository? reservations;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Wrap(
        spacing: Space.xs,
        runSpacing: Space.xs,
        children: [
          for (final hold in board.holds)
            ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.padded,
              avatar: const Icon(Icons.event_available, size: 18),
              label: Text(
                '${hold.plate} · ${Formatters.time(hold.until.toLocal())}',
              ),
              onPressed: () => showHoldSheet(context, hold, reservations),
            ),
          if (board.holds.isEmpty) Text(l10n.slotBoardNoHolds),
        ],
      ),
    );
  }
}
