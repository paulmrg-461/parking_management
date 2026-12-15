import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../shifts/application/shift_cubit.dart';

class ShiftBanner extends StatelessWidget {
  const ShiftBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final ShiftCubit cubit;
    try {
      cubit = context.watch<ShiftCubit>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    if (cubit.state.status != ShiftStatus.loaded ||
        cubit.state.current != null) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.sm),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_outlined, color: scheme.onErrorContainer),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              context.l10n.checkOutNoShift,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          TextButton(
            onPressed: () => context.go('/shift'),
            child: Text(context.l10n.shiftOpen),
          ),
        ],
      ),
    );
  }
}
