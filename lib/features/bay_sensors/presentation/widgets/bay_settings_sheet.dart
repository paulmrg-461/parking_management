import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/state/submission.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/number_stepper.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../../../core/widgets/submission_feedback.dart';
import '../../application/bay_settings_cubit.dart';
import '../../domain/entities/bay_sensor.dart';

Future<void> showBaySettingsSheet(
  BuildContext context,
  BaySettingsCubit cubit,
) {
  unawaited(cubit.load());
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => BlocProvider<BaySettingsCubit>.value(
      value: cubit,
      child: const _BaySettingsSheet(),
    ),
  );
}

class _BaySettingsSheet extends StatelessWidget {
  const _BaySettingsSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: BlocConsumer<BaySettingsCubit, BaySettingsState>(
          listenWhen: (_, current) => switch (current) {
            BaySettingsLoaded(:final submission) =>
              submission is SubmissionFailed,
            _ => false,
          },
          listener: (context, state) {
            final submission = state is BaySettingsLoaded
                ? state.submission
                : const SubmissionIdle();
            if (submission is SubmissionFailed) {
              showErrorSnack(
                context,
                context.l10n.errorText(submission.message, submission.failure),
              );
            }
          },
          builder: (context, state) => switch (state) {
            BaySettingsLoading() => const Padding(
              padding: EdgeInsets.all(Space.md),
              child: SkeletonPulse(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 180, height: 22),
                    SizedBox(height: Space.md),
                    SkeletonBox(width: 240),
                    SizedBox(height: Space.md),
                    SkeletonBox(width: 240),
                    SizedBox(height: Space.md),
                    SkeletonBox(width: 240),
                  ],
                ),
              ),
            ),
            BaySettingsFailure(:final failure) => ErrorState(
              message: context.l10n.failure(failure),
              onRetry: () => context.read<BaySettingsCubit>().load(),
            ),
            BaySettingsLoaded(:final settings, :final submission) =>
              _SettingsForm(settings: settings, submission: submission),
          },
        ),
      ),
    );
  }
}

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({required this.settings, required this.submission});

  final BaySensorSettings settings;
  final Submission submission;

  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  late int _debounce = widget.settings.debounceSeconds;
  late int _stale = widget.settings.staleMinutes;
  late int _flap = widget.settings.flapPerHour;
  late int _grace = widget.settings.mismatchGraceMinutes;
  late int _cooldown = widget.settings.cooldownMinutes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final busy = widget.submission.isInProgress;
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: ListView(
        children: [
          Text(l10n.baySettingsTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: Space.xs),
          Text(l10n.baySettingsHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: Space.md),
          NumberStepper(
            label: l10n.baySettingsDebounce,
            value: _debounce,
            min: 5,
            max: 300,
            step: 5,
            onChanged: (value) => setState(() => _debounce = value),
          ),
          NumberStepper(
            label: l10n.baySettingsStale,
            value: _stale,
            min: 2,
            max: 60,
            onChanged: (value) => setState(() => _stale = value),
          ),
          NumberStepper(
            label: l10n.baySettingsFlap,
            value: _flap,
            min: 3,
            max: 120,
            onChanged: (value) => setState(() => _flap = value),
          ),
          NumberStepper(
            label: l10n.baySettingsGrace,
            value: _grace,
            min: 1,
            max: 60,
            onChanged: (value) => setState(() => _grace = value),
          ),
          NumberStepper(
            label: l10n.baySettingsCooldown,
            value: _cooldown,
            min: 1,
            max: 1440,
            step: 5,
            onChanged: (value) => setState(() => _cooldown = value),
          ),
          const SizedBox(height: Space.md),
          FilledButton.icon(
            key: const Key('bay_settings_save'),
            onPressed: busy ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(l10n.actionSave),
          ),
        ],
      ),
    );
  }

  void _save() {
    unawaited(
      context.read<BaySettingsCubit>().save(
        BaySensorSettings(
          debounceSeconds: _debounce,
          staleMinutes: _stale,
          flapPerHour: _flap,
          mismatchGraceMinutes: _grace,
          cooldownMinutes: _cooldown,
        ),
      ),
    );
  }
}
