import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import 'slot_board_helpers.dart';
import 'slot_sheets.dart';

class SlotCell extends StatelessWidget {
  const SlotCell._({
    required this.group,
    this.session,
    this.hold,
    this.index,
    this.maintenance = false,
  });

  factory SlotCell.session(SlotSession session) =>
      SlotCell._(group: session.group, session: session);

  factory SlotCell.hold(SlotHold hold) =>
      SlotCell._(group: hold.group, hold: hold);

  factory SlotCell.free(SlotGroup group, {required int index}) =>
      SlotCell._(group: group, index: index);

  factory SlotCell.maintenance(SlotGroup group) =>
      SlotCell._(group: group, maintenance: true);

  final SlotGroup group;
  final SlotSession? session;
  final SlotHold? hold;
  final int? index;
  final bool maintenance;

  static const _maxCellTextScale = 1.3;

  bool get _occupied => session != null;
  bool get _held => hold != null;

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

  Color _tint(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    return switch ((_occupied, _held)) {
      (true, _) => scheme.primary,
      (_, true) => status.pending,
      _ => maintenance ? scheme.outline : status.success,
    };
  }

  String _label(AppLocalizations l10n) => _occupied
      ? l10n.slotOccupied
      : _held
      ? l10n.slotReserved
      : maintenance
      ? l10n.slotMaintenance
      : l10n.slotFree;

  String? get _detail => session?.plate ?? hold?.plate;

  bool get _longStay => _occupied && isLongStay(session!.entryTime);

  String _semantics(AppLocalizations l10n, String label) {
    return switch ((_occupied, _held)) {
      (true, _) =>
        '$label ${session!.plate}, '
            '${elapsedLabel(l10n, session!.entryTime)}'
            '${_longStay ? ', ${l10n.checkOutLongStay}' : ''}',
      (_, true) =>
        '$label ${hold!.plate}, '
            '${l10n.reservationUntil(Formatters.time(hold!.until.toLocal()))}',
      _ when maintenance => '$label ${slotGroupLabel(l10n, group)}',
      _ => '$label ${slotGroupLabel(l10n, group)} ${index ?? ''}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = _label(l10n);
    final semantics = _semantics(l10n, label);
    return Semantics(
      label: semantics,
      button: !maintenance,
      excludeSemantics: true,
      child: Tooltip(
        message: semantics,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.sm),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.sm),
            onTap: _onTap(context),
            child: _SlotCellSurface(cell: this, label: label),
          ),
        ),
      ),
    );
  }

  VoidCallback? _onTap(BuildContext context) {
    if (_occupied) {
      return () => showSessionSheet(context, session!);
    }
    if (_held) {
      return () => showHoldSheet(context, hold!);
    }
    return maintenance ? null : () => context.go('/check-in');
  }
}

class _SlotCellSurface extends StatelessWidget {
  const _SlotCellSurface({required this.cell, required this.label});

  final SlotCell cell;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = cell._tint(context);
    return Container(
      decoration: _decoration(context, tint),
      padding: const EdgeInsets.all(Space.xs / 2),
      child: CustomPaint(
        painter: cell.maintenance ? StripesPainter(scheme.outline) : null,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: SlotCell._maxCellTextScale,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: _SlotCellContent(cell: cell, label: label),
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _decoration(BuildContext context, Color tint) {
    final scheme = Theme.of(context).colorScheme;
    final occupied = cell._occupied;
    return BoxDecoration(
      color: cell.maintenance
          ? scheme.surfaceContainerHighest
          : Color.alphaBlend(
              tint.withValues(alpha: occupied ? 0.10 : 0.14),
              scheme.surface,
            ),
      borderRadius: BorderRadius.circular(Radii.sm),
      border: Border.all(
        color: occupied
            ? scheme.outlineVariant
            : cell.maintenance
            ? scheme.outline
            : tint.withValues(alpha: 0.7),
        width: 1.2,
      ),
    );
  }
}

class _SlotCellContent extends StatelessWidget {
  const _SlotCellContent({required this.cell, required this.label});

  final SlotCell cell;
  final String label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final detail = cell._detail;
    final occupied = cell._occupied;
    final caption = occupied
        ? elapsedLabel(l10n, cell.session!.entryTime)
        : cell._held
        ? Formatters.time(cell.hold!.until.toLocal())
        : '${cell.index ?? ''}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SlotCellIcon(cell: cell),
        const SizedBox(height: 2),
        Text(
          detail ?? label,
          maxLines: 1,
          textAlign: TextAlign.center,
          style: cell._primaryStyle(context, plate: detail != null),
        ),
        _SlotCellCaption(cell: cell, caption: caption),
      ],
    );
  }
}

class _SlotCellCaption extends StatelessWidget {
  const _SlotCellCaption({required this.cell, required this.caption});

  final SlotCell cell;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final text = cell._detail == null
        ? (cell.maintenance ? context.l10n.slotMaintenanceShort : '')
        : caption;
    return Text(
      text,
      maxLines: 1,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }
}

class _SlotCellIcon extends StatelessWidget {
  const _SlotCellIcon({required this.cell});

  final SlotCell cell;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = cell._tint(context);
    final IconData icon;
    final Color color;
    if (cell._longStay) {
      icon = Icons.warning_amber_rounded;
      color = scheme.error;
    } else if (cell.maintenance) {
      icon = Icons.build_circle_outlined;
      color = tint;
    } else {
      icon = slotGroupIcon(cell.group);
      color = cell._occupied ? scheme.onSurfaceVariant : tint;
    }
    return Icon(icon, size: 18, color: color);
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
