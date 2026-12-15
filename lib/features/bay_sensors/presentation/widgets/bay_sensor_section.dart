import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/state/submission.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/number_stepper.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../../core/widgets/submission_feedback.dart';
import '../../application/bay_sensors_cubit.dart';
import '../../domain/commands/bay_commands.dart';
import '../../domain/entities/bay_occupancy.dart';
import '../../domain/entities/bay_sensor.dart';

/// The sensor block of the bay editor: what channel reports this bay, its
/// health and threshold, or the free channels the admin can map. Advisory
/// only: a bay works with or without a sensor.
class BaySensorSection extends StatefulWidget {
  const BaySensorSection({
    super.key,
    required this.spotId,
    required this.cubit,
    this.canEdit = true,
  });

  final int spotId;
  final BaySensorsCubit cubit;
  final bool canEdit;

  @override
  State<BaySensorSection> createState() => _BaySensorSectionState();
}

class _BaySensorSectionState extends State<BaySensorSection> {
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return BlocConsumer<BaySensorsCubit, BaySensorsState>(
      bloc: widget.cubit,
      listenWhen: (_, current) => switch (current) {
        BaySensorsLoaded(:final submission) => submission is SubmissionFailed,
        BaySensorsEmpty(:final submission) => submission is SubmissionFailed,
        _ => false,
      },
      listener: (context, state) {
        final submission = switch (state) {
          BaySensorsLoaded(:final submission) => submission,
          BaySensorsEmpty(:final submission) => submission,
          _ => const SubmissionIdle(),
        };
        if (submission is SubmissionFailed) {
          showErrorSnack(
            context,
            context.l10n.errorText(submission.message, submission.failure),
          );
        }
      },
      builder: (context, state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.sensors_outlined, size: 18),
              const SizedBox(width: Space.xs),
              Text(l10n.baySensorSection, style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: Space.xs),
          switch (state) {
            BaySensorsLoading() => Text(
              l10n.baySensorNoReport,
              style: theme.textTheme.bodySmall,
            ),
            BaySensorsFailure(:final failure) => Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.failure(failure),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                TextButton(
                  onPressed: widget.cubit.load,
                  child: Text(l10n.actionRetry),
                ),
              ],
            ),
            BaySensorsEmpty() => Text(
              widget.canEdit ? l10n.baySensorSelectEmpty : l10n.baySensorNone,
              style: theme.textTheme.bodySmall,
            ),
            BaySensorsLoaded(:final unmapped) => switch (state.forSpot(
              widget.spotId,
            )) {
              final sensor? => _MappedSensor(
                sensor: sensor,
                cubit: widget.cubit,
                canEdit: widget.canEdit,
              ),
              null => _UnmappedSensor(
                unmapped: unmapped,
                spotId: widget.spotId,
                cubit: widget.cubit,
                canEdit: widget.canEdit,
              ),
            },
          },
        ],
      ),
    );
  }
}

class _MappedSensor extends StatefulWidget {
  const _MappedSensor({
    required this.sensor,
    required this.cubit,
    required this.canEdit,
  });

  final BaySensor sensor;
  final BaySensorsCubit cubit;
  final bool canEdit;

  @override
  State<_MappedSensor> createState() => _MappedSensorState();
}

class _MappedSensorState extends State<_MappedSensor> {
  late double _threshold = widget.sensor.threshold;
  late double _hysteresis = widget.sensor.hysteresis;

  @override
  void didUpdateWidget(covariant _MappedSensor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sensor.id != widget.sensor.id ||
        oldWidget.sensor.threshold != widget.sensor.threshold ||
        oldWidget.sensor.hysteresis != widget.sensor.hysteresis) {
      _threshold = widget.sensor.threshold;
      _hysteresis = widget.sensor.hysteresis;
    }
  }

  Future<void> _unmap() async {
    final l10n = context.l10n;
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.baySensorUnmapTitle,
        body: l10n.baySensorUnmapBody(widget.sensor.spotCode ?? ''),
        confirmLabel: l10n.baySensorUnmap,
        destructive: true,
      ),
    );
    if (confirmed && mounted) {
      await widget.cubit.unmap(widget.sensor.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final sensor = widget.sensor;
    final unit = sensor.type.unit;
    return Column(
      key: const Key('bay_sensor_mapped'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${l10n.baySensorHub(sensor.hubName)} · '
          '${l10n.baySensorChannel(sensor.channel)}',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            StatusChip(
              label: _stateLabel(l10n, sensor.state),
              tone: switch (sensor.state) {
                BayState.free => StatusTone.success,
                BayState.occupied => StatusTone.pending,
                BayState.unknown => StatusTone.neutral,
              },
            ),
            StatusChip(
              label: _healthLabel(l10n, sensor.health),
              tone: sensor.health == BayHealth.ok
                  ? StatusTone.success
                  : StatusTone.warning,
            ),
            StatusChip(
              label: _typeLabel(l10n, sensor.type),
              tone: StatusTone.neutral,
            ),
            if (sensor.flapsLastHour > 0)
              StatusChip(
                label: l10n.baySensorFlaps(sensor.flapsLastHour),
                tone: StatusTone.warning,
              ),
          ],
        ),
        const SizedBox(height: Space.xs),
        Text(
          sensor.lastReportAt == null
              ? l10n.baySensorNoReport
              : l10n.baySensorLastReport(
                  Formatters.dateTime(sensor.lastReportAt!),
                ),
          style: theme.textTheme.bodySmall,
        ),
        if (sensor.lastRaw case final raw? when unit.isNotEmpty)
          Text(
            l10n.baySensorRaw('${raw.toStringAsFixed(0)} $unit'),
            style: theme.textTheme.bodySmall,
          ),
        if (widget.canEdit) ...[
          const SizedBox(height: Space.sm),
          NumberStepper(
            label: l10n.baySensorThreshold,
            value: _threshold.round(),
            min: 0,
            max: 4000,
            step: 50,
            onChanged: (value) => setState(() => _threshold = value.toDouble()),
          ),
          NumberStepper(
            label: l10n.baySensorHysteresis,
            value: _hysteresis.round(),
            min: 0,
            max: 1000,
            step: 25,
            onChanged: (value) =>
                setState(() => _hysteresis = value.toDouble()),
          ),
          const SizedBox(height: Space.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const Key('bay_sensor_save_threshold'),
              onPressed: () => widget.cubit.setThreshold(
                SensorThresholdUpdate(
                  sensorId: sensor.id,
                  threshold: _threshold,
                  hysteresis: _hysteresis,
                ),
              ),
              icon: const Icon(Icons.tune),
              label: Text(l10n.baySensorSaveThreshold),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const Key('bay_sensor_unmap'),
              onPressed: _unmap,
              icon: const Icon(Icons.link_off),
              label: Text(l10n.baySensorUnmap),
            ),
          ),
        ],
      ],
    );
  }
}

class _UnmappedSensor extends StatelessWidget {
  const _UnmappedSensor({
    required this.unmapped,
    required this.spotId,
    required this.cubit,
    required this.canEdit,
  });

  final List<BaySensor> unmapped;
  final int spotId;
  final BaySensorsCubit cubit;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (!canEdit) {
      return Text(l10n.baySensorAdminOnly, style: theme.textTheme.bodySmall);
    }
    if (unmapped.isEmpty) {
      return Text(l10n.baySensorSelectEmpty, style: theme.textTheme.bodySmall);
    }
    return Column(
      key: const Key('bay_sensor_unmapped'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.baySensorNone, style: theme.textTheme.bodyMedium),
        Text(l10n.baySensorNoneHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: Space.xs),
        Text(l10n.baySensorSelectTitle, style: theme.textTheme.labelMedium),
        for (final sensor in unmapped)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              '${l10n.baySensorHub(sensor.hubName)} · '
              '${l10n.baySensorChannel(sensor.channel)}',
            ),
            subtitle: Text(_typeLabel(l10n, sensor.type)),
            trailing: FilledButton.tonal(
              key: Key('bay_sensor_map_${sensor.id}'),
              onPressed: () =>
                  cubit.map(MapBaySensor(spotId: spotId, sensorId: sensor.id)),
              child: Text(l10n.baySensorMap),
            ),
          ),
      ],
    );
  }
}

String _stateLabel(AppLocalizations l10n, BayState state) => switch (state) {
  BayState.free => l10n.bayStateFree,
  BayState.occupied => l10n.bayStateOccupied,
  BayState.unknown => l10n.bayStateUnknown,
};

String _healthLabel(AppLocalizations l10n, BayHealth health) =>
    switch (health) {
      BayHealth.ok => l10n.baySensorHealthOk,
      BayHealth.stale => l10n.baySensorHealthStale,
      BayHealth.fault => l10n.baySensorHealthFault,
      BayHealth.flapping => l10n.baySensorHealthFlapping,
      BayHealth.unmapped => l10n.baySensorHealthUnmapped,
      BayHealth.neverSeen => l10n.baySensorHealthNeverSeen,
    };

String _typeLabel(AppLocalizations l10n, BaySensorType type) => switch (type) {
  BaySensorType.ultrasonic => l10n.baySensorTypeUltrasonic,
  BaySensorType.magnetic => l10n.baySensorTypeMagnetic,
  BaySensorType.contact => l10n.baySensorTypeContact,
};
