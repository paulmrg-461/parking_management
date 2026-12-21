import 'dart:async';
import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/dialog_header.dart';
import '../../../../core/widgets/number_stepper.dart';
import '../../application/barrier_cubit.dart';
import '../../domain/commands/barrier_config_update.dart';
import '../../domain/entities/barrier.dart';

Future<void> showBarrierConfigSheet(
  BuildContext context,
  Barrier barrier,
  BarrierCubit cubit,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _BarrierConfigSheet(barrier: barrier, cubit: cubit),
  );
}

class _BarrierConfigSheet extends StatefulWidget {
  const _BarrierConfigSheet({required this.barrier, required this.cubit});

  final Barrier barrier;
  final BarrierCubit cubit;

  @override
  State<_BarrierConfigSheet> createState() => _BarrierConfigSheetState();
}

class _BarrierConfigSheetState extends State<_BarrierConfigSheet> {
  late final BarrierConfig _config =
      widget.barrier.config ?? const BarrierConfig();
  late BarrierDirection _direction = _config.direction;
  late String _openOnCheckin = _config.openOnCheckin;
  late String _openOnPaidExit = _config.openOnPaidExit;
  late bool _pass = _config.openForPassEntry;
  late int _hold = _config.openHoldMs;
  late int _maxOpen = _config.maxOpenSeconds;
  late int _postClear = _config.postClearDelayMs;
  late int _ttl = _config.commandTtlSeconds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: ListView(
            children: [
              DialogHeader(
                icon: Icons.tune,
                title: l10n.barrierConfigTitle,
                subtitle: widget.barrier.cameraName == null
                    ? null
                    : '${l10n.barrierConfigCamera}: '
                          '${widget.barrier.cameraName}',
              ),
              const SizedBox(height: Space.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<BarrierDirection>(
                        segments: [
                          ButtonSegment(
                            value: BarrierDirection.entry,
                            label: Text(l10n.barrierDirectionEntry),
                          ),
                          ButtonSegment(
                            value: BarrierDirection.exit,
                            label: Text(l10n.barrierDirectionExit),
                          ),
                        ],
                        selected: {_direction},
                        onSelectionChanged: (selection) =>
                            setState(() => _direction = selection.first),
                      ),
                      const SizedBox(height: Space.md),
                      _ruleField(
                        label: l10n.barrierConfigOpenOnCheckin,
                        value: _openOnCheckin,
                        onChanged: (value) =>
                            setState(() => _openOnCheckin = value),
                      ),
                      const SizedBox(height: Space.sm),
                      _ruleField(
                        label: l10n.barrierConfigOpenOnPaidExit,
                        value: _openOnPaidExit,
                        onChanged: (value) =>
                            setState(() => _openOnPaidExit = value),
                      ),
                      SwitchListTile(
                        key: const Key('barrier_config_pass'),
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.barrierConfigPass),
                        subtitle: Text(l10n.barrierConfigPassWarning),
                        value: _pass,
                        onChanged: (value) => setState(() => _pass = value),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.md,
                    Space.md,
                    Space.md,
                    Space.xs,
                  ),
                  child: Column(
                    children: [
                      NumberStepper(
                        label: l10n.barrierConfigHold,
                        value: _hold,
                        min: 200,
                        max: 30000,
                        step: 100,
                        onChanged: (value) => setState(() => _hold = value),
                      ),
                      NumberStepper(
                        label: l10n.barrierConfigMaxOpen,
                        value: _maxOpen,
                        min: 5,
                        max: 120,
                        onChanged: (value) =>
                            setState(() => _maxOpen = value),
                      ),
                      NumberStepper(
                        label: l10n.barrierConfigPostClear,
                        value: _postClear,
                        min: 500,
                        max: 10000,
                        step: 100,
                        onChanged: (value) =>
                            setState(() => _postClear = value),
                      ),
                      NumberStepper(
                        label: l10n.barrierConfigTtl,
                        value: _ttl,
                        min: 10,
                        max: 120,
                        onChanged: (value) => setState(() => _ttl = value),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              FilledButton.icon(
                key: const Key('barrier_config_save'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(Layout.primaryAction),
                ),
                onPressed: _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(l10n.barrierSave),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ruleField({
    required String label,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    final l10n = context.l10n;
    return DropdownButtonFormField<String>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem(
          value: 'never',
          child: Text(l10n.barrierConfigRuleNever),
        ),
        DropdownMenuItem(
          value: 'lpr_only',
          child: Text(l10n.barrierConfigRuleLpr),
        ),
        DropdownMenuItem(
          value: 'always',
          child: Text(l10n.barrierConfigRuleAlways),
        ),
      ],
      onChanged: (selected) {
        if (selected != null) onChanged(selected);
      },
    );
  }

  void _save() {
    unawaited(
      widget.cubit.saveConfig(
        BarrierConfigUpdate(
          deviceId: widget.barrier.deviceId,
          direction: _direction,
          openOnCheckin: _openOnCheckin,
          openOnPaidExit: _openOnPaidExit,
          openForPassEntry: _pass,
          openHoldMs: _hold,
          maxOpenSeconds: _maxOpen,
          postClearDelayMs: _postClear,
          commandTtlSeconds: _ttl,
        ),
      ),
    );
    Navigator.of(context).pop();
  }
}
