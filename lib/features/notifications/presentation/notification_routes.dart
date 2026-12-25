import '../domain/entities/app_notification.dart';

/// Where a notification should take the user when tapped.
String? routeForNotification(AppNotification notification) {
  final plate = notification.data['plate'];
  final historyRoute = plate is String && plate.isNotEmpty
      ? '/history?plate=${Uri.encodeQueryComponent(plate)}'
      : null;
  return switch (notification.type) {
    'shift_closed' => '/shift',
    'monthly_pass_expiring' ||
    'monthly_pass_renewed' ||
    'pass_renewal_paid' => '/monthly-passes',
    'check_in' || 'check_out' || 'overstay' || 'online_payment' => historyRoute,
    'online_payment_review' => historyRoute,
    // One exit opens its vehicle; a group, the records of the lot.
    'exit_backdated' ||
    'exit_free_validation' => historyRoute ?? '/records',
    'public_reservation' ||
    'waitlist_joined' ||
    'waitlist_offer' => '/reservations',
    'cash_anomaly' => '/anomalies',
    'feedback_low' => '/satisfaction',
    'fiscal_document_failed' || 'fiscal_resolution_low' => '/invoicing',
    'device_offline' || 'device_online' || 'device_auth_failed' => '/devices',
    'lpr_pending' || 'lpr_exit' || 'lpr_blacklisted' => '/gate',
    'barrier_manual_open' ||
    'barrier_command_failed' ||
    'barrier_fault' => '/barrier',
    // A bay discrepancy is fixed on the board (dismiss) or in the bay editor.
    'bay_mismatch' => '/',
    'bay_sensor_unhealthy' => '/spots',
    _ => null,
  };
}
