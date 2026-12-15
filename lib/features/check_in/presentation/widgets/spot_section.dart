import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/utils/vehicle_groups.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../home/application/dashboard_cubit.dart';
import '../../../spots/domain/entities/parking_spot.dart';
import '../../../spots/presentation/widgets/spot_picker.dart';
import '../../application/vehicle_lookup_cubit.dart';

/// Bay picker for the vehicle's capacity group (cars, motorcycles or the
/// unlimited heavy group). Hidden while the group is unknown or the site has
/// no map. [onStale] fires when the selected bay stopped being free.
class SpotSection extends StatelessWidget {
  const SpotSection({
    super.key,
    required this.lookup,
    required this.categoryId,
    required this.selectedId,
    required this.onSelected,
    required this.onStale,
  });

  final VehicleLookupState lookup;
  final int? categoryId;
  final int? selectedId;
  final ValueChanged<int?> onSelected;
  final VoidCallback onStale;

  @override
  Widget build(BuildContext context) {
    final map = _groupMap(context);
    if (map == null) {
      return const SizedBox.shrink();
    }
    final occupied = {for (final session in map.sessions) ?session.spotId};
    final selected = selectedId;
    final stale =
        selected != null &&
        !map.spots.any(
          (spot) =>
              spot.id == selected && spot.active && !occupied.contains(spot.id),
        );
    if (stale) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          onStale();
        }
      });
    }
    return SpotPicker(
      spots: map.spots,
      sessions: map.sessions,
      selectedId: selectedId,
      onSelected: onSelected,
    );
  }

  String? get _groupName => switch (lookup) {
    VehicleLookupFound(:final categoryName) => categoryName,
    VehicleLookupNotFound(:final categories) =>
      categories
          .where((category) => category.id == categoryId)
          .map((category) => category.name)
          .firstOrNull,
    _ => null,
  };

  String? get _group {
    final name = _groupName;
    if (name == null) {
      return null;
    }
    if (isCarGroup(name)) {
      return 'car';
    }
    return isMotoGroup(name) ? 'moto' : 'heavy';
  }

  /// Bays of the vehicle's group on the configured map, or `null` when the
  /// picker stays hidden.
  ({List<ParkingSpot> spots, List<SlotSession> sessions})? _groupMap(
    BuildContext context,
  ) {
    final group = _group;
    if (group == null) {
      return null;
    }
    try {
      final state = context.watch<DashboardCubit>().state;
      if (state is! DashboardLoaded) {
        return null;
      }
      final spots = [
        for (final spot in state.slotBoard.spots)
          if (spot.group.name == group) spot,
      ];
      if (spots.isEmpty) {
        return null;
      }
      final ids = {for (final spot in spots) spot.id};
      return (
        spots: spots,
        sessions: [
          for (final session in state.slotBoard.sessions)
            if (session.spotId case final id? when ids.contains(id)) session,
        ],
      );
    } on ProviderNotFoundException {
      // Isolated tests may not provide the dashboard cubit.
      return null;
    }
  }
}
