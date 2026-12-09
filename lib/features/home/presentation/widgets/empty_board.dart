import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/empty_state.dart';
import 'slot_board_helpers.dart';

class EmptyBoard extends StatelessWidget {
  const EmptyBoard({super.key, required this.configure});

  final bool configure;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.slotBoardTitle, style: slotTitleStyle(context)),
            const SizedBox(height: Space.sm),
            EmptyState(
              message: l10n.slotBoardEmpty,
              icon: Icons.grid_view_outlined,
              action: configure
                  ? FilledButton.icon(
                      onPressed: () => context.go('/spots'),
                      icon: const Icon(Icons.grid_view_rounded),
                      label: Text(l10n.spotsTitle),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
