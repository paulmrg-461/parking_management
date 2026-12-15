import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../bay_sensors/domain/entities/bay_occupancy.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../spots/domain/entities/parking_spot.dart';
import '../../../spots/presentation/widgets/spot_cell_view.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import 'long_stay_badge.dart';
import 'slot_sheets.dart';

class SpotCell extends StatelessWidget {
  const SpotCell({
    super.key,
    required this.spot,
    this.session,
    this.reservations,
    this.sensor,
    this.size = SpotCellView.cellSize,
  });

  final ParkingSpot spot;
  final SlotSession? session;
  final ReservationRepository? reservations;
  final BayReading? sensor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final active = spot.active;
    final occupied = session != null;
    final longStay = occupied && isLongStay(session!.entryTime);

    final content = SpotCellView(
      spot: spot,
      size: size,
      occupied: occupied,
      sensor: sensor,
      primary: occupied ? session!.plate : spot.code,
      secondary: !active
          ? l10n.slotMaintenanceShort
          : occupied
          ? elapsedLabel(l10n, session!.entryTime)
          : l10n.slotFree,
    );

    final semantics = !active
        ? '${l10n.slotMaintenance} ${spot.code}'
        : occupied
        ? '${l10n.slotOccupied} ${session!.plate}, ${spot.code}, '
              '${elapsedLabel(l10n, session!.entryTime)}'
              '${longStay ? ', ${l10n.checkOutLongStay}' : ''}'
        : '${l10n.slotFree} ${spot.code}';
    return Semantics(
      label: semantics,
      // Free bays act too: they open check-in with the bay preselected.
      button: active,
      excludeSemantics: true,
      child: Tooltip(
        message: semantics,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.sm),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.sm),
            onTap: occupied
                ? () => showSessionSheet(context, session!, spotCode: spot.code)
                : active
                ? () => context.go('/check-in?spot=${spot.id}')
                : null,
            child: LongStayBadge(show: longStay, child: content),
          ),
        ),
      ),
    );
  }
}
