import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../bay_sensors/domain/entities/bay_occupancy.dart';
import '../../../check_out/domain/entities/slot_board.dart';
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
    this.occupancy,
  });

  final SlotBoard board;
  final SlotFilter filter;
  final ValueChanged<SlotFilter> onFilter;
  final BayOccupancy? occupancy;

  @override
  Widget build(BuildContext context) {
    if (board.isEmpty) {
      return EmptyBoard(configure: context.readLotAdmin());
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _BoardHeader(board: board),
            const SizedBox(height: Space.sm),
            SlotFilters(board: board, selected: filter, onSelected: onFilter),
            _BoardBody(
              board: board,
              filter: filter,
              occupancy: occupancy,
              groups: _groups(),
            ),
          ],
        ),
      ),
    );
  }

  List<SlotGroup> _groups() => [
    for (final group in SlotGroup.values)
      if (_showsGroup(group)) group,
  ];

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

class _BoardHeader extends StatelessWidget {
  const _BoardHeader({required this.board});

  final SlotBoard board;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final free = board.carCapacity > 0 || board.motoCapacity > 0
        ? slotFree(board, SlotGroup.car) + slotFree(board, SlotGroup.moto)
        : 0;
    return Row(
      children: [
        const Icon(Icons.grid_view_rounded, size: 20),
        const SizedBox(width: Space.xs),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(l10n.slotBoardTitle, style: slotTitleStyle(context)),
          ),
        ),
        if (board.carCapacity > 0 || board.motoCapacity > 0)
          StatusChip(
            label: l10n.slotBoardFree(free),
            tone: StatusTone.success,
          ),
      ],
    );
  }
}

class _BoardBody extends StatelessWidget {
  const _BoardBody({
    required this.board,
    required this.filter,
    required this.groups,
    this.occupancy,
  });

  final SlotBoard board;
  final SlotFilter filter;
  final BayOccupancy? occupancy;
  final List<SlotGroup> groups;

  @override
  Widget build(BuildContext context) {
    if (filter == SlotFilter.holds) {
      return _HoldsOnly(board: board);
    }
    if (board.hasMap) {
      return _MapBody(board: board, filter: filter, occupancy: occupancy);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final group in groups)
          SlotGroupSection(board: board, group: group, onlyHolds: false),
      ],
    );
  }
}

class _HoldsOnly extends StatelessWidget {
  const _HoldsOnly({required this.board});

  final SlotBoard board;

  @override
  Widget build(BuildContext context) {
    if (board.holds.isNotEmpty) {
      return HoldsStrip(board: board);
    }
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: Text(
        context.l10n.slotBoardNoHolds,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _MapBody extends StatelessWidget {
  const _MapBody({required this.board, required this.filter, this.occupancy});

  final SlotBoard board;
  final SlotFilter filter;
  final BayOccupancy? occupancy;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SpotMap(board: board, filter: filter, occupancy: occupancy),
        if (board.holds.isNotEmpty) HoldsStrip(board: board),
        if (board.unassignedSessions.isNotEmpty)
          _UnassignedSessions(count: board.unassignedSessions.length),
      ],
    );
  }
}

class _UnassignedSessions extends StatelessWidget {
  const _UnassignedSessions({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: Space.sm),
      child: Text(
        count == 1
            ? l10n.slotNoSpotAssignedOne
            : l10n.slotNoSpotAssigned(count),
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}
