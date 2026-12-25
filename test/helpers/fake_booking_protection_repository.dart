import 'dart:async';

import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/settings/domain/entities/booking_protection.dart';
import 'package:parking_management/features/settings/domain/repositories/booking_protection_repository.dart';

/// In-memory port fake for the booking protection section.
class FakeBookingProtectionRepository implements BookingProtectionRepository {
  FakeBookingProtectionRepository([
    this.stored = const BookingProtection(
      lotId: 1,
      captcha: false,
      hourlyLimit: 20,
    ),
  ]);

  BookingProtection? stored;
  Failure? loadError;
  Failure? saveError;

  /// When set, `save` waits for it (double-submission tests).
  Completer<void>? saveGate;
  CaptchaServer server = CaptchaServer.unknown;

  /// When set, `captchaServer` waits for it (late answers).
  Completer<void>? serverGate;
  int loads = 0;
  final saves = <BookingProtection>[];

  @override
  Future<BookingProtection?> load() async {
    loads++;
    if (loadError case final error?) {
      throw error;
    }
    return stored;
  }

  @override
  Future<CaptchaServer> captchaServer() async {
    await serverGate?.future;
    return server;
  }

  @override
  Future<BookingProtection> save(
    BookingProtection next, {
    required BookingProtection base,
  }) async {
    saves.add(next);
    await saveGate?.future;
    if (saveError case final error?) {
      throw error;
    }
    return stored = next;
  }
}
