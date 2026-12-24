import 'package:equatable/equatable.dart';

/// Whether the server holds the Turnstile secret. Without it, a lot that
/// requires the captcha refuses every web booking.
enum CaptchaServer {
  /// No clear answer: offline, an error, or a server older than the question.
  unknown,
  missing,
  ready,
}

/// Bot protection of the public booking page of one lot
/// (`parking_settings.public_booking_*`).
class BookingProtection extends Equatable {
  const BookingProtection({
    required this.lotId,
    required this.captcha,
    required this.hourlyLimit,
  });

  /// Same range the server enforces.
  static const minHourlyLimit = 1;
  static const maxHourlyLimit = 1000;

  final int lotId;

  /// Customers must pass Cloudflare Turnstile to book online.
  final bool captcha;

  /// Public holds accepted within one hour.
  final int hourlyLimit;

  /// The typed ceiling, or null when it is not a number in range.
  static int? parseHourlyLimit(String input) {
    final value = int.tryParse(input.trim());
    return value == null || value < minHourlyLimit || value > maxHourlyLimit
        ? null
        : value;
  }

  BookingProtection copyWith({bool? captcha, int? hourlyLimit}) =>
      BookingProtection(
        lotId: lotId,
        captcha: captcha ?? this.captcha,
        hourlyLimit: hourlyLimit ?? this.hourlyLimit,
      );

  @override
  List<Object?> get props => [lotId, captcha, hourlyLimit];
}
