import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import 'slot_board_helpers.dart';
import 'slot_sheets.dart';

class SlotCell extends StatelessWidget {
  const SlotCell._({
    required this.group,
    this.session,
    this.hold,
    this.index,
    this.maintenance = false,
    this.reservations,
  });

  factory SlotCell.session(SlotSession session) =>
      SlotCell._(group: session.group, session: session);

  factory SlotCell.hold(SlotHold hold, {ReservationRepository? reservations}) =>
      SlotCell._(group: hold.group, hold: hold, reservations: reservations);

  factory SlotCell.free(SlotGroup group, {required int index}) =>
      SlotCell._(group: group, index: index);

  factory SlotCell.maintenance(SlotGroup group) =>
      SlotCell._(group: group, maintenance: true);

  final SlotGroup group;
  final SlotSession? session;
  final SlotHold? hold;
  final int? index;
  final bool maintenance;
  final ReservationRepository? reservations;

  static const _maxCellTextScale = 1.3;

  /// Plates use the shared plate style at label size; status words stay
  /// plain so the two never look alike.
  TextStyle? _primaryStyle(BuildContext context, {required bool plate}) {
    final theme = Theme.of(context);
    final small = theme.textTheme.labelSmall;
    final base = plate
        ? PlateText.styleFor(
            context,
            PlateSize.medium,
          ).copyWith(fontSize: small?.fontSize, letterSpacing: 0.5)
        : small?.copyWith(fontWeight: FontWeight.w500);
    return base?.copyWith(color: theme.colorScheme.onSurface);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    final occupied = session != null;
    final held = hold != null;
    final tint = switch ((occupied, held)) {
      (true, _) => scheme.primary,
      (_, true) => status.pending,
      _ => maintenance ? scheme.outline : status.success,
    };
    final label = occupied
        ? l10n.slotOccupied
        : held
        ? l10n.slotReserved
        : maintenance
        ? l10n.slotMaintenance
        : l10n.slotFree;
    final longStay = occupied && isLongStay(session!.entryTime);
    final detail = session?.plate ?? hold?.plate;
    final caption = occupied
        ? elapsedLabel(l10n, session!.entryTime)
        : held
        ? Formatters.time(hold!.until.toLocal())
        : '${index ?? ''}';

    final content = Container(
      decoration: BoxDecoration(
        color: maintenance
            ? scheme.surfaceContainerHighest
            : Color.alphaBlend(
                tint.withValues(alpha: occupied ? 0.10 : 0.14),
                scheme.surface,
              ),
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(
          color: occupied
              ? scheme.outlineVariant
              : maintenance
              ? scheme.outline
              : tint.withValues(alpha: 0.7),
          width: 1.2,
        ),
      ),
      padding: const EdgeInsets.all(Space.xs / 2),
      child: CustomPaint(
        painter: maintenance ? StripesPainter(scheme.outline) : null,
        // Large text settings grow the labels up to 1.3x, then the cell
        // content scales down to fit instead of overflowing the fixed tile.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: _maxCellTextScale,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    longStay
                        ? Icons.warning_amber_rounded
                        : maintenance
                        ? Icons.build_circle_outlined
                        : slotGroupIcon(group),
                    size: 18,
                    color: longStay
                        ? scheme.error
                        : occupied
                        ? scheme.onSurfaceVariant
                        : tint,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detail ?? label,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: _primaryStyle(context, plate: detail != null),
                  ),
                  Text(
                    detail == null
                        ? (maintenance ? l10n.slotMaintenanceShort : '')
                        : caption,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final semantics = switch ((occupied, held)) {
      (true, _) =>
        '$label ${session!.plate}, '
            '${elapsedLabel(l10n, session!.entryTime)}'
            '${longStay ? ', ${l10n.checkOutLongStay}' : ''}',
      (_, true) =>
        '$label ${hold!.plate}, '
            '${l10n.reservationUntil(Formatters.time(hold!.until.toLocal()))}',
      _ when maintenance => '$label ${slotGroupLabel(l10n, group)}',
      _ => '$label ${slotGroupLabel(l10n, group)} ${index ?? ''}',
    };
    final cell = Semantics(
      label: semantics,
      // Every cell acts: a free one starts a check-in.
      button: !maintenance,
      excludeSemantics: true,
      child: Tooltip(
        message: semantics,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.sm),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.sm),
            onTap: occupied
                ? () => showSessionSheet(context, session!)
                : held
                ? () => showHoldSheet(context, hold!, reservations)
                : maintenance
                ? null
                : () => context.go('/check-in'),
            child: content,
          ),
        ),
      ),
    );
    return cell;
  }
}

/// Diagonal hatching for out-of-service cells, readable in both themes
/// without hiding the label (state is not colour-only).
class StripesPainter extends CustomPainter {
  const StripesPainter(this.color);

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
  bool shouldRepaint(covariant StripesPainter oldDelegate) =>
      oldDelegate.color != color;
}
