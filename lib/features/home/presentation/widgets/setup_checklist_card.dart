import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/icon_tile.dart';
import '../../../check_out/domain/entities/lot_setup_status.dart';
import '../../application/dashboard_cubit.dart';
import '../../../lots/presentation/lot_role_context.dart';

/// Admin-only onboarding card: shows the missing setup steps of a new site
/// and links to the screen that fixes each one. Hidden once the site is ready
/// or when the status RPC failed.
class SetupChecklistCard extends StatelessWidget {
  const SetupChecklistCard({super.key});

  @override
  Widget build(BuildContext context) {
    if (!context.readLotAdmin()) {
      return const SizedBox.shrink();
    }
    return BlocBuilder<DashboardCubit, DashboardState>(
      buildWhen: (previous, current) =>
          previous is! DashboardLoaded ||
          current is! DashboardLoaded ||
          previous.setup != current.setup,
      builder: (context, state) => _SetupCard(
        setup: state is DashboardLoaded
            ? state.setup
            : LotSetupStatus.unknown,
      ),
    );
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({required this.setup});

  final LotSetupStatus setup;

  @override
  Widget build(BuildContext context) {
    if (!setup.known || setup.complete) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SetupHeader(setup: setup),
              const SizedBox(height: Space.sm),
              LinearProgressIndicator(
                value: setup.doneSteps / LotSetupStatus.totalSteps,
                minHeight: 6,
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
              const SizedBox(height: Space.xs),
              _SetupSteps(setup: setup),
            ],
          ),
        ),
      ),
    );
  }
}

class _SetupHeader extends StatelessWidget {
  const _SetupHeader({required this.setup});

  final LotSetupStatus setup;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const IconTile(icon: Icons.checklist_outlined),
        const SizedBox(width: Space.sm),
        Expanded(child: _SetupTitles(setup: setup)),
      ],
    );
  }
}

class _SetupTitles extends StatelessWidget {
  const _SetupTitles({required this.setup});

  final LotSetupStatus setup;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.setupTitle, style: theme.textTheme.titleSmall),
        Text(
          l10n.setupProgress(setup.doneSteps, LotSetupStatus.totalSteps),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SetupSteps extends StatelessWidget {
  const _SetupSteps({required this.setup});

  final LotSetupStatus setup;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final steps = [
      (setup.hasCategories, l10n.setupCategories, l10n.setupCategoriesHint, '/categories'),
      (setup.hasTariffs, l10n.setupTariffs, l10n.setupTariffsHint, '/tariffs'),
      (setup.hasCapacity, l10n.setupCapacity, l10n.setupCapacityHint, '/settings'),
      (setup.hasIdentity, l10n.setupIdentity, l10n.setupIdentityHint, '/settings'),
    ];
    return Column(
      children: [
        for (final (done, title, hint, route) in steps)
          _SetupStep(
            done: done,
            title: title,
            hint: hint,
            onTap: () => context.go(route),
          ),
      ],
    );
  }
}

class _SetupStep extends StatelessWidget {
  const _SetupStep({
    required this.done,
    required this.title,
    required this.hint,
    required this.onTap,
  });

  final bool done;
  final String title;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.sm),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Layout.minTouch),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: _SetupStepRow(done: done, title: title, hint: hint),
        ),
      ),
    );
  }
}

class _SetupStepRow extends StatelessWidget {
  const _SetupStepRow({
    required this.done,
    required this.title,
    required this.hint,
  });

  final bool done;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = done
        ? StatusColors.of(context).success
        : scheme.onSurfaceVariant;
    return Row(
      children: [
        Icon(
          done ? Icons.check_circle : Icons.radio_button_unchecked,
          size: 22,
          color: color,
        ),
        const SizedBox(width: Space.sm),
        Expanded(child: _SetupStepTexts(title: title, hint: hint)),
        if (!done)
          Icon(Icons.chevron_right, size: 18, color: scheme.onSurfaceVariant),
      ],
    );
  }
}

class _SetupStepTexts extends StatelessWidget {
  const _SetupStepTexts({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        Text(
          hint,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
