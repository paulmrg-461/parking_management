import '../../../../core/l10n/l10n.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/already_stored_dialog.dart';
import '../../domain/entities/parking_session.dart';

/// Everything the operator may have changed in the retry, as it was saved.
AlreadyStoredDialog alreadyStoredEntry(
  AppLocalizations l10n,
  ParkingSession stored,
) => AlreadyStoredDialog(
  title: l10n.checkInStoredTitle(stored.plate),
  lines: [
    l10n.checkInStoredEntry(Formatters.dateTime(stored.entryTime)),
    if (stored.spotCode case final spot?) l10n.checkInStoredSpot(spot),
    l10n.checkInStoredKeys(stored.leftKeys ? l10n.cfYes : l10n.cfNo),
    l10n.checkInStoredPhotos('${stored.photoCount}'),
  ],
  actionLabel: l10n.checkInStoredOpen,
);
