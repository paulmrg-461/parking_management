import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../shifts/application/shift_cubit.dart';
import '../../../../core/widgets/icon_tile.dart';

/// Compact shift state on Home: open/close from the cash screen.
class ShiftCard extends StatelessWidget {
  const ShiftCard({super.key});

  @override
  Widget build(BuildContext context) {
    final ShiftCubit? cubit;
    try {
      cubit = context.watch<ShiftCubit>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final state = cubit.state;
    final shift = state.current;
    final unavailable = state.status == ShiftStatus.failure;
    final open = shift != null;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => context.go('/shift'),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(icon: open ? Icons.point_of_sale : Icons.lock_open),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      unavailable
                          ? l10n.shiftUnavailable
                          : open
                          ? l10n.shiftOpenTitle
                          : l10n.shiftNoOpen,
                      style: textTheme.titleSmall,
                    ),
                  ),
                  if (open)
                    StatusChip(
                      label: l10n.statusOpen,
                      tone: StatusTone.success,
                    ),
                  const SizedBox(width: Space.xs),
                  const Icon(Icons.chevron_right, size: 18),
                ],
              ),
              const SizedBox(height: Space.sm),
              Text(
                unavailable
                    ? l10n.errorUnknown
                    : open
                    ? '${l10n.shiftExpectedCash}: '
                          '${Formatters.money(shift.expectedCash)} · '
                          '${l10n.shiftSessions}: ${shift.sessionCount}'
                    : l10n.homeShift,
                style: textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
