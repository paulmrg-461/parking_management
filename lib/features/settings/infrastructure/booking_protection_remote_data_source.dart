import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/supabase_error_mapper.dart';
import '../domain/entities/booking_protection.dart';

/// The protection columns plus the version of the settings row they live in.
typedef BookingProtectionRow = ({BookingProtection protection, int version});

abstract class BookingProtectionRemoteDataSource {
  Future<BookingProtectionRow?> fetch(int lotId);

  /// `captcha_status` of the `public-booking` function; never throws.
  Future<CaptchaServer> captchaServer();

  /// `rpc/set_public_booking_protection`; fields equal to [base] travel as
  /// null, which keeps the stored value.
  Future<BookingProtection> save(
    BookingProtection next, {
    required BookingProtection base,
  });
}

class SupabaseBookingProtectionRemoteDataSource
    implements BookingProtectionRemoteDataSource {
  SupabaseBookingProtectionRemoteDataSource(this._client);

  final SupabaseClient _client;

  static const _lotHeader = 'x-lot-id';
  static const _columns =
      'public_booking_captcha, public_booking_hourly_limit, version';

  @override
  Future<BookingProtectionRow?> fetch(int lotId) async {
    try {
      final rows = await _client
          .from('parking_settings')
          .select(_columns)
          .eq('lot_id', lotId)
          .limit(1)
          .setHeader(_lotHeader, '$lotId');
      return rows.isEmpty ? null : _row(rows.first, lotId);
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  BookingProtectionRow _row(Map<String, dynamic> json, int lotId) => (
    protection: BookingProtection(
      lotId: lotId,
      captcha: json['public_booking_captcha'] as bool,
      hourlyLimit: (json['public_booking_hourly_limit'] as num).toInt(),
    ),
    version: (json['version'] as num).toInt(),
  );

  @override
  Future<CaptchaServer> captchaServer() async {
    try {
      // Only the action: a function too old to know it then has nothing to
      // book and refuses the call.
      final response = await _client.functions.invoke(
        'public-booking',
        body: {'action': 'captcha_status'},
      );
      final data = response.data;
      return switch (data is Map ? data['captcha_configured'] : null) {
        true => CaptchaServer.ready,
        false => CaptchaServer.missing,
        _ => CaptchaServer.unknown,
      };
    } catch (_) {
      return CaptchaServer.unknown;
    }
  }

  @override
  Future<BookingProtection> save(
    BookingProtection next, {
    required BookingProtection base,
  }) async {
    try {
      final result = await _client
          .rpc<Map<String, dynamic>>(
            'set_public_booking_protection',
            params: {
              'p_captcha': next.captcha == base.captcha ? null : next.captcha,
              'p_hourly_limit': next.hourlyLimit == base.hourlyLimit
                  ? null
                  : next.hourlyLimit,
            },
          )
          .setHeader(_lotHeader, '${next.lotId}');
      return next.copyWith(
        captcha: result['captcha'] as bool,
        hourlyLimit: (result['hourly_limit'] as num).toInt(),
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }
}
