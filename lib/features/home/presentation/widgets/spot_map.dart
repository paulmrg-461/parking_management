import 'package:flutter/material.dart';

import '../../../../core/theme/tokens.dart';
import '../../../bay_sensors/domain/entities/bay_occupancy.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../spots/domain/entities/parking_spot.dart';
import '../../../spots/presentation/widgets/spot_cell_view.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import 'empty_spot_cell.dart';
import 'slot_filter.dart';
import 'spot_cell.dart';

/// The site's physical map: one cell per bay, positioned by the admin. Free
/// bays show their code, occupied ones the plate and elapsed time, and
/// out-of-service bays the striped maintenance state.
class SpotMap extends StatelessWidget {
  const SpotMap({
    super.key,
    required this.board,
    required this.filter,
    this.reservations,
    this.occupancy,
  });

  final SlotBoard board;
  final SlotFilter filter;
  final ReservationRepository? reservations;
  final BayOccupancy? occupancy;

  bool _shows(ParkingSpot spot) => switch (filter) {
    SlotFilter.all => true,
    SlotFilter.car => spot.group == SlotGroup.car,
    SlotFilter.moto => spot.group == SlotGroup.moto,
    SlotFilter.holds => false,
  };

  @override
  Widget build(BuildContext context) {
    final spots = [
      for (final spot in board.spots)
        if (_shows(spot)) spot,
    ];
    if (spots.isEmpty) {
      return const SizedBox.shrink();
    }
    final rows =
        spots.map((spot) => spot.row).reduce((a, b) => a > b ? a : b) + 1;
    final cols =
        spots.map((spot) => spot.col).reduce((a, b) => a > b ? a : b) + 1;
    final byCell = {for (final spot in spots) '${spot.row}:${spot.col}': spot};
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The dashboard scales the whole map uniformly to fit the card (it
          // never distorts individual cells) and scrolls only when the phone
          // is narrower than the minimum readable cell.
          final available = constraints.maxWidth;
          final rawSize = available.isFinite
              ? (available - SpotCellView.cellGap * (cols - 1)) / cols
              : SpotCellView.cellSize;
          final size = rawSize
              .clamp(SpotCellView.minBoardSize, SpotCellView.cellSize)
              .toDouble();
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var row = 0; row < rows; row++)
                  Padding(
                    padding: const EdgeInsets.only(
                      bottom: SpotCellView.cellGap,
                    ),
                    child: Row(
                      children: [
                        for (var col = 0; col < cols; col++)
                          Padding(
                            padding: const EdgeInsets.only(
                              right: SpotCellView.cellGap,
                            ),
                            child: switch (byCell['$row:$col']) {
                              final spot? => SpotCell(
                                spot: spot,
                                session: board.sessionAt(spot),
                                reservations: reservations,
                                sensor: occupancy?.of(spot.id),
                                size: size,
                              ),
                              _ => EmptySpotCell(
                                key: ValueKey('empty_${row}_$col'),
                                size: size,
                              ),
                            },
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
