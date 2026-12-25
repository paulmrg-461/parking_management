import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../domain/entities/open_session.dart';

/// Plate shown for a session; the view always carries it, the fallback only
/// covers rows synced before the plate column existed.
String plateOfSession(BuildContext context, OpenSession session) =>
    session.plate.isEmpty
    ? context.l10n.unknownVehicle(session.vehicleId)
    : session.plate;
