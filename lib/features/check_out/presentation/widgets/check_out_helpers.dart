import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/receipt/payment_method.dart';
import '../../domain/entities/open_session.dart';

/// Plate shown for a session; the view always carries it, the fallback only
/// covers rows synced before the plate column existed.
String plateOfSession(BuildContext context, OpenSession session) =>
    session.plate.isEmpty
    ? context.l10n.unknownVehicle(session.vehicleId)
    : session.plate;

/// The method preselected before a pass is detected. A remembered monthly
/// pass is meaningless without an active pass, so it falls back to cash.
PaymentMethod basePaymentMethod(PaymentMethod? remembered) =>
    remembered == null || remembered == PaymentMethod.monthlyPass
    ? PaymentMethod.cash
    : remembered;
