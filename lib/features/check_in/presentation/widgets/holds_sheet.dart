import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../reservations/domain/entities/reservation.dart';

/// Active holds in a sheet: the code the customer shows (#7), the plate, the
/// category and the expiry. Tapping one fills the plate.
class HoldsSheet extends StatelessWidget {
  const HoldsSheet({super.key, required this.holds});

  final List<Reservation> holds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _title(context, l10n.checkInHoldLookupTitle),
            if (holds.isEmpty)
              Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Text(l10n.checkInHoldLookupEmpty),
              )
            else
              Flexible(child: _list(context)),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
  }

  Widget _title(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.sm),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
  );

  Widget _list(BuildContext context) => ListView.separated(
    shrinkWrap: true,
    itemCount: holds.length,
    separatorBuilder: (_, _) => const Divider(height: 1),
    itemBuilder: (context, index) => _tile(context, holds[index]),
  );

  Widget _tile(BuildContext context, Reservation hold) {
    final l10n = context.l10n;
    final until = Formatters.dateTime(hold.reservedUntil.toLocal());
    final name = hold.customerName?.trim() ?? '';
    return ListTile(
      key: ValueKey('hold_${hold.id}'),
      minVerticalPadding: Space.sm,
      leading: CircleAvatar(
        child: Text(
          '#${hold.id}',
          style: Theme.of(context).textTheme.labelSmall,
        ),
      ),
      title: PlateText(hold.plate),
      subtitle: Text(
        [
          if (name.isNotEmpty) name,
          hold.categoryName,
          '${l10n.bookingUntil} $until',
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => Navigator.of(context).pop(hold),
    );
  }
}
