import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../loyalty/presentation/loyalty_progress_chip.dart';
import '../../../reservations/domain/entities/reservation.dart';
import 'already_inside_banner.dart';
import 'hold_banner.dart';

/// Scan and "find reservation" shortcuts above the plate field.
class PlateActions extends StatelessWidget {
  const PlateActions({
    super.key,
    required this.canScan,
    required this.onScan,
    required this.holdCount,
    required this.onFindHold,
  });

  final bool canScan;
  final VoidCallback onScan;
  final int holdCount;
  final VoidCallback onFindHold;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canScan) ...[
          Tooltip(
            message: l10n.plateScanTooltip,
            child: FilledButton.tonalIcon(
              key: const Key('check_in_scan_plate'),
              onPressed: onScan,
              icon: const Icon(Icons.camera_alt),
              label: Text(l10n.plateScanAction),
            ),
          ),
          const SizedBox(height: Space.sm),
        ],
        if (holdCount > 0) ...[
          OutlinedButton.icon(
            key: const Key('check_in_hold_lookup'),
            onPressed: onFindHold,
            icon: const Icon(Icons.confirmation_number_outlined),
            label: Text(l10n.checkInHoldLookup(holdCount)),
          ),
          const SizedBox(height: Space.sm),
        ],
      ],
    );
  }
}

/// Everything that reacts to the typed plate, under the field: loyalty,
/// suggestions, "already inside", "repeat last" and the reservation hold.
class PlateHints extends StatelessWidget {
  const PlateHints({
    super.key,
    required this.showLoyalty,
    required this.suggestions,
    required this.onPick,
    required this.insidePlate,
    required this.onChargeInside,
    required this.repeatPlate,
    required this.onRepeat,
    required this.hold,
    required this.onCancelHold,
  });

  final bool showLoyalty;
  final List<String> suggestions;
  final ValueChanged<String> onPick;

  /// Plate of the open session for the typed plate (null = not inside).
  final String? insidePlate;
  final VoidCallback onChargeInside;

  /// Last checked-in plate, offered while the field is empty.
  final String? repeatPlate;
  final VoidCallback onRepeat;
  final Reservation? hold;
  final VoidCallback onCancelHold;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLoyalty) const LoyaltyProgressChip(),
        if (suggestions.isNotEmpty) _suggestions(),
        if (insidePlate case final plate?)
          AlreadyInsideBanner(plate: plate, onCharge: onChargeInside),
        if (repeatPlate case final plate?)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActionChip(
              avatar: const Icon(Icons.replay, size: 18),
              label: Text(context.l10n.checkInRepeat(plate)),
              onPressed: onRepeat,
            ),
          ),
        if (hold case final hold?) ...[
          const SizedBox(height: Space.sm),
          HoldBanner(hold: hold, onCancel: onCancelHold),
        ],
      ],
    );
  }

  Widget _suggestions() => Padding(
    padding: const EdgeInsets.only(top: Space.sm),
    child: Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        for (final suggestion in suggestions)
          ActionChip(
            avatar: const Icon(Icons.history, size: 18),
            label: Text(suggestion),
            onPressed: () => onPick(suggestion),
          ),
      ],
    ),
  );
}
