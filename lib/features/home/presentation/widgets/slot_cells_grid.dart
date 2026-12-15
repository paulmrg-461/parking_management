import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import 'slot_cell.dart';

class SlotCellsGrid extends StatelessWidget {
  const SlotCellsGrid({
    super.key,
    required this.sessions,
    required this.holds,
    required this.group,
    required this.capacity,
    required this.outOfService,
    required this.onlyHolds,
    this.reservations,
  });

  final List<SlotSession> sessions;
  final List<SlotHold> holds;
  final SlotGroup group;
  final int capacity;
  final int outOfService;
  final bool onlyHolds;
  final ReservationRepository? reservations;

  static const _target = 76.0;

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[];
    if (onlyHolds) {
      cells.addAll(
        holds.map((hold) => SlotCell.hold(hold, reservations: reservations)),
      );
    } else {
      cells.addAll(sessions.map(SlotCell.session));
      cells.addAll(
        holds.map((hold) => SlotCell.hold(hold, reservations: reservations)),
      );
      // Heavy vehicles have no configured capacity: one cell per car.
      final maintenance = capacity == 0 ? 0 : outOfService.clamp(0, capacity);
      for (var i = 0; i < maintenance; i++) {
        cells.add(SlotCell.maintenance(group));
      }
      final freeCells = capacity == 0
          ? 0
          : (capacity - sessions.length - holds.length - maintenance).clamp(
              0,
              capacity,
            );
      for (var i = 0; i < freeCells; i++) {
        cells.add(SlotCell.free(group, index: i + 1));
      }
    }
    if (cells.isEmpty) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = (width / _target).floor().clamp(2, 12);
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: Space.xs,
          crossAxisSpacing: Space.xs,
          childAspectRatio: 1,
          children: cells,
        );
      },
    );
  }
}
