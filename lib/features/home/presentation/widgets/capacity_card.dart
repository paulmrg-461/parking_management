import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../check_out/domain/entities/capacity_snapshot.dart';
import '../../application/dashboard_cubit.dart';
import 'capacity_reservations.dart';
import 'capacity_row.dart';
import '../../../../core/widgets/kpi_header.dart';

/// Space configuration vs. what is inside: cars + pickups, motorcycles and
/// cars that left their keys. `0` appears as "no limit" with no bar.
class CapacityCard extends StatelessWidget {
  const CapacityCard({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DashboardCubit, DashboardState>(
      builder: (context, state) {
        if (state is! DashboardLoaded) {
          return const SizedBox.shrink();
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KpiHeader(
                  icon: Icons.speed_outlined,
                  title: context.l10n.homeCapacityTitle,
                ),
                const SizedBox(height: Space.sm),
                ..._rows(context, state.capacity),
                if (state.capacity.reservationsActive > 0)
                  CapacityReservations(capacity: state.capacity),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _rows(BuildContext context, CapacitySnapshot capacity) {
    final l10n = context.l10n;
    return [
      CapacityRow(
        icon: Icons.directions_car_outlined,
        label: l10n.homeCapacityCars,
        open: capacity.carOpen,
        reserved: capacity.carReserved,
        capacity: capacity.carCapacity,
        available: capacity.carAvailable,
        outOfService: capacity.carOutOfService,
        full: capacity.carsFull,
      ),
      CapacityRow(
        icon: Icons.two_wheeler_outlined,
        label: l10n.homeCapacityMotos,
        open: capacity.motoOpen,
        reserved: capacity.motoReserved,
        capacity: capacity.motoCapacity,
        available: capacity.motoAvailable,
        outOfService: capacity.motoOutOfService,
        full: capacity.motosFull,
      ),
      CapacityRow(
        icon: Icons.key_outlined,
        label: l10n.homeCapacityKeys,
        open: capacity.keysOpen,
        capacity: capacity.keyCapacity,
        available: capacity.keyCapacity,
        full: capacity.keysFull,
      ),
    ];
  }
}
