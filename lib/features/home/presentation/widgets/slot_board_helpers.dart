import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../bay_sensors/application/bay_occupancy_cubit.dart';
import '../../../bay_sensors/domain/entities/bay_occupancy.dart';
import '../../../check_out/domain/entities/slot_board.dart';

/// Sensor layer of the board, when the page provides it. Advisory: the dots
/// never change a cell's colour or the counts.
BayOccupancy? slotSensorLayer(BuildContext context) {
  try {
    return context.select<BayOccupancyCubit, BayOccupancy?>(
      (cubit) => switch (cubit.state) {
        BayOccupancyLoaded(:final occupancy) => occupancy,
        _ => null,
      },
    );
  } on ProviderNotFoundException {
    return null;
  }
}

TextStyle? slotTitleStyle(BuildContext context) =>
    Theme.of(context).textTheme.titleMedium;

int slotCapacityOf(SlotBoard board, SlotGroup group) => switch (group) {
  SlotGroup.car => board.carCapacity,
  SlotGroup.moto => board.motoCapacity,
  SlotGroup.heavy => 0,
};

int slotFree(SlotBoard board, SlotGroup group) {
  final capacity = slotCapacityOf(board, group);
  if (capacity == 0) {
    return 0;
  }
  final used =
      board.sessionsIn(group).length +
      board.holdsIn(group).length +
      board.outOfServiceIn(group);
  return (capacity - used).clamp(0, capacity);
}

String slotGroupLabel(AppLocalizations l10n, SlotGroup group) =>
    switch (group) {
      SlotGroup.car => l10n.homeCapacityCars,
      SlotGroup.moto => l10n.homeCapacityMotos,
      SlotGroup.heavy => l10n.slotBoardHeavy,
    };

IconData slotGroupIcon(SlotGroup group) => switch (group) {
  SlotGroup.car => Icons.directions_car,
  SlotGroup.moto => Icons.two_wheeler,
  SlotGroup.heavy => Icons.local_shipping,
};
