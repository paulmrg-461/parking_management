import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../domain/entities/vehicle_history.dart';

/// Operator actions for the vehicle: owner contact, notes, check-in and (only
/// when [canBlacklist], i.e. a platform admin) the global blacklist toggle.
class HistoryActions extends StatelessWidget {
  const HistoryActions({
    super.key,
    required this.history,
    required this.canBlacklist,
    required this.onOwner,
    required this.onNotes,
    required this.onWhatsapp,
    required this.onCheckIn,
    required this.onBlacklist,
  });

  final VehicleHistory history;
  final bool canBlacklist;
  final VoidCallback onOwner;
  final VoidCallback onNotes;
  final VoidCallback onWhatsapp;
  final VoidCallback onCheckIn;
  final VoidCallback onBlacklist;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasOwner = history.ownerName != null || history.ownerPhone != null;
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: Space.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _ownerChip(l10n),
          if (hasOwner)
            IconButton(
              tooltip: l10n.vehicleEditOwner,
              icon: const Icon(Icons.edit_outlined, size: Space.md + Space.xs),
              onPressed: onOwner,
            ),
          TextButton.icon(
            onPressed: onNotes,
            icon: const Icon(Icons.notes_outlined),
            label: Text(
              history.notes == null || history.notes!.isEmpty
                  ? l10n.vehicleAddNotes
                  : l10n.vehicleEditNotes,
            ),
          ),
          if (history.openSessions == 0)
            TextButton.icon(
              onPressed: onCheckIn,
              icon: const Icon(Icons.login),
              label: Text(l10n.vehicleCheckInAction),
            ),
          if (canBlacklist)
            TextButton.icon(
              onPressed: onBlacklist,
              icon: Icon(history.isBlacklisted ? Icons.lock_open : Icons.block),
              label: Text(
                history.isBlacklisted
                    ? l10n.vehicleUnblock
                    : l10n.vehicleBlacklist,
              ),
            ),
        ],
      ),
    );
  }

  Widget _ownerChip(AppLocalizations l10n) {
    if (history.ownerPhone != null) {
      return ActionChip(
        avatar: const Icon(Icons.phone, size: Space.md + Space.xs),
        label: Text(history.ownerPhone!),
        onPressed: onWhatsapp,
      );
    }
    final named = history.ownerName != null;
    return ActionChip(
      avatar: Icon(
        named ? Icons.add_ic_call_outlined : Icons.person_add_alt_1_outlined,
        size: Space.md + Space.xs,
      ),
      label: Text(named ? l10n.vehicleAddPhone : l10n.vehicleAddOwner),
      onPressed: onOwner,
    );
  }
}
