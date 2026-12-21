import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../bay_sensors/domain/entities/bay_occupancy.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../domain/entities/parking_spot.dart';

/// The bay drawing shared by the map editor and the dashboard board, so the
/// board is an exact copy of the configured layout: same size, colors, stripes
/// and group icon.
class SpotCellView extends StatelessWidget {
  const SpotCellView({
    super.key,
    required this.spot,
    this.primary,
    this.secondary,
    this.size = cellSize,
    this.highlighted = false,
    this.occupied = false,
    this.sensor,
    this.longStay = false,
  });

  /// Edge of one bay, in logical pixels.
  static const cellSize = 72.0;

  /// Gap between bays, identical in the editor and the board.
  static const cellGap = 6.0;

  /// Smallest bay the dashboard draws when it scales the map to fit.
  static const minBoardSize = 56.0;

  final ParkingSpot spot;

  /// Big text (plate when occupied, else the bay code).
  final String? primary;

  /// Small text (elapsed time, "Libre", "Mant."…).
  final String? secondary;
  final double size;
  final bool highlighted;

  /// A car is inside: the bay is blue (primary) instead of green, so free and
  /// occupied bays are easy to tell apart.
  final bool occupied;

  /// What the bay sensor reports. Advisory only: it paints a dot and never
  /// changes the bay's color, the capacity or a session.
  final BayReading? sensor;

  /// A vehicle has been inside beyond the usual day: paints a warning mark
  /// with a semantics label (never color-only).
  final bool longStay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    final active = spot.active;
    final tint = !active
        ? scheme.outline
        : occupied
        ? scheme.primary
        : status.success;
    final scale = size / cellSize;
    final cell = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: highlighted
            ? scheme.primaryContainer.withValues(alpha: 0.4)
            : !active
            ? scheme.surfaceContainerHighest
            : Color.alphaBlend(
                tint.withValues(alpha: occupied ? 0.18 : 0.14),
                scheme.surface,
              ),
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(
          color: highlighted
              ? scheme.primary
              : active
              ? tint.withValues(alpha: 0.7)
              : scheme.outline,
          width: highlighted ? 2 : 1.2,
        ),
      ),
      padding: const EdgeInsets.all(2),
      child: CustomPaint(
        painter: !active ? _StripesPainter(scheme.outline) : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              !active ? Icons.build_circle_outlined : _groupIcon(spot.group),
              size: (16 * scale).clamp(10.0, 16.0),
              color: active ? tint : scheme.outline,
            ),
            const SizedBox(height: 2),
            Text(
              primary ?? spot.code,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: (10 * scale).clamp(7.0, 10.0),
                height: 1.1,
                fontFamily: primary != null && primary != spot.code
                    ? 'monospace'
                    : null,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            if (secondary case final text?)
              Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: (8 * scale).clamp(6.0, 8.0),
                  height: 1.1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
    final warning = longStay
        ? PositionedDirectional(
            top: Space.xxs,
            end: Space.xxs,
            child: Semantics(
              label: context.l10n.checkOutLongStay,
              child: Icon(
                Icons.warning_amber_rounded,
                size: Space.md,
                color: scheme.error,
              ),
            ),
          )
        : null;
    final cellWithWarning = warning == null
        ? cell
        : Stack(clipBehavior: Clip.none, children: [cell, warning]);
    if (sensor == null) {
      return cellWithWarning;
    }
    final mark = _SensorMark.of(context, sensor!);
    return Stack(
      children: [
        cellWithWarning,
        Positioned(
          bottom: 3,
          right: 3,
          child: Semantics(
            label: mark.label,
            child: Tooltip(
              message: mark.label,
              child: Container(
                key: const Key('spot_sensor_dot'),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: mark.color,
                  shape: BoxShape.circle,
                  border: Border.all(color: scheme.surface, width: 1),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The dot that reports what the bay sensor sees: green free, blue occupied,
/// amber when the sensor itself is not trustworthy.
class _SensorMark {
  const _SensorMark(this.color, this.label);

  final Color color;
  final String label;

  static _SensorMark of(BuildContext context, BayReading reading) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    return switch (reading.health) {
      BayHealth.stale => _SensorMark(status.warning, l10n.baySensorStale),
      BayHealth.fault => _SensorMark(scheme.error, l10n.baySensorFault),
      BayHealth.flapping => _SensorMark(status.warning, l10n.baySensorFlapping),
      BayHealth.unmapped => _SensorMark(scheme.outline, l10n.baySensorUnmapped),
      BayHealth.neverSeen => _SensorMark(scheme.outline, l10n.baySensorUnknown),
      BayHealth.ok => switch (reading.state) {
        BayState.free => _SensorMark(status.success, l10n.baySensorFree),
        BayState.occupied => _SensorMark(
          scheme.primary,
          l10n.baySensorOccupied,
        ),
        BayState.unknown => _SensorMark(scheme.outline, l10n.baySensorUnknown),
      },
    };
  }
}

IconData _groupIcon(SlotGroup group) => switch (group) {
  SlotGroup.car => Icons.directions_car,
  SlotGroup.moto => Icons.two_wheeler,
  SlotGroup.heavy => Icons.local_shipping,
};

/// Diagonal hatching for out-of-service bays; the label stays readable.
class _StripesPainter extends CustomPainter {
  const _StripesPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..strokeWidth = 2;
    const step = 8.0;
    for (var offset = -size.height; offset < size.width; offset += step) {
      canvas.drawLine(
        Offset(offset, size.height),
        Offset(offset + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StripesPainter oldDelegate) =>
      oldDelegate.color != color;
}
