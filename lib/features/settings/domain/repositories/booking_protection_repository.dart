import '../entities/booking_protection.dart';

/// Online only by design: nothing is cached or queued, because a captcha
/// switch replayed later could block bookings when nobody is watching.
abstract class BookingProtectionRepository {
  /// Values of the active lot; null when it has no settings row yet.
  Future<BookingProtection?> load();

  /// Whether the server can verify a captcha. Never throws: any failure is
  /// [CaptchaServer.unknown].
  Future<CaptchaServer> captchaServer();

  /// Writes to the lot of [next] only the fields that differ from [base]
  /// (lot admins). Returns the values the server stored.
  Future<BookingProtection> save(
    BookingProtection next, {
    required BookingProtection base,
  });
}
