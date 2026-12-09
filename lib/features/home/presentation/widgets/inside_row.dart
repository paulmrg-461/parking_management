import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../check_out/domain/entities/open_session.dart';

/// One car inside: plate, elapsed time and flags. Opens the charge dialog
/// directly (like the slot board). Stays over 24 h are flagged with an icon and
/// text, never with colour alone.
class InsideRow extends StatelessWidget {
  const InsideRow({super.key, required this.session, required this.plate});

  final OpenSession session;
  final String plate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final longStay = isLongStay(session.entryTime);
    final elapsed = elapsedLabel(l10n, session.entryTime);
    return Semantics(
      button: true,
      label: [
        plate,
        elapsed,
        if (longStay) l10n.checkOutLongStay,
        if (session.hasPass) l10n.paymentMonthlyPass,
        if (session.leftKeys) l10n.checkInLeftKeysShort,
        if (session.photoCount > 0) l10n.sessionPhotos(session.photoCount),
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.sm),
        onTap: () =>
            context.go('/check-out?scan=${Uri.encodeQueryComponent(plate)}'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Layout.minTouch),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: _RowContent(
              session: session,
              plate: plate,
              elapsed: elapsed,
              longStay: longStay,
            ),
          ),
        ),
      ),
    );
  }
}

class _RowContent extends StatelessWidget {
  const _RowContent({
    required this.session,
    required this.plate,
    required this.elapsed,
    required this.longStay,
  });

  final OpenSession session;
  final String plate;
  final String elapsed;
  final bool longStay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        CircleAvatar(
          radius: Space.md - Space.xs,
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
          child: Icon(
            Icons.directions_car,
            size: Space.md,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            plate,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: PlateText.styleFor(context, PlateSize.medium),
          ),
        ),
        const SizedBox(width: Space.sm),
        _Elapsed(text: elapsed, longStay: longStay),
        ..._flags(context),
      ],
    );
  }

  List<Widget> _flags(BuildContext context) {
    final l10n = context.l10n;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return [
      if (session.hasPass) ...[
        const SizedBox(width: Space.sm),
        StatusChip(
          label: l10n.paymentMonthlyPass,
          tone: StatusTone.success,
          icon: Icons.card_membership,
        ),
      ],
      if (session.leftKeys) ...[
        const SizedBox(width: Space.xs),
        Icon(Icons.key_outlined, size: Space.md, color: muted),
      ],
      if (session.photoCount > 0) ...[
        const SizedBox(width: Space.xs),
        Icon(Icons.photo_camera_outlined, size: Space.md, color: muted),
      ],
    ];
  }
}

/// Elapsed time; a stay beyond 24 h adds a warning icon and the "Over 24 h"
/// word in the error colour.
class _Elapsed extends StatelessWidget {
  const _Elapsed({required this.text, required this.longStay});

  final String text;
  final bool longStay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!longStay) {
      return Text(text, style: theme.textTheme.bodySmall);
    }
    final color = theme.colorScheme.error;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.warning_amber_rounded, size: Space.md, color: color),
        const SizedBox(width: Space.xs),
        Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
