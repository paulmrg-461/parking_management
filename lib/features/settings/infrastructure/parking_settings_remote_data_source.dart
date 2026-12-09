import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/error/failure.dart';
import '../../../core/lot/lot_session.dart';
import '../../../core/network/supabase_error_mapper.dart';
import '../../../core/network/versioned_write.dart';
import '../domain/entities/parking_settings.dart';
import '../domain/entities/region_status.dart';
import 'models/parking_settings_dto.dart';

abstract class ParkingSettingsRemoteDataSource {
  Future<ParkingSettings> fetch();

  /// Updates the settings row of [lotId] (the active lot when `null`).
  ///
  /// [fields] may be a partial row: only those keys are written, so a text
  /// edit never clobbers a logo someone else uploaded.
  Future<ParkingSettings> patch(
    Map<String, dynamic> fields, {
    int? lotId,
    int? baseVersion,
  });

  Future<ParkingSettings> uploadLogo(Uint8List bytes);

  Future<ParkingSettings> uploadCover(Uint8List bytes);

  Future<Uint8List> fetchLogo();

  Future<String> resetLegalPolicy();

  /// `rpc/lot_region_status` for the active lot (lot admins).
  Future<RegionStatus> regionStatus();
}

class SupabaseParkingSettingsRemoteDataSource
    implements ParkingSettingsRemoteDataSource {
  SupabaseParkingSettingsRemoteDataSource(this._client, this._lots);

  final SupabaseClient _client;
  final LotSession _lots;

  static const _table = 'parking_settings';
  static const _bucket = 'branding';

  @override
  Future<ParkingSettings> fetch() async {
    try {
      // RLS returns only the active lot's row; `order` keeps it deterministic
      // for the single-lot fallback.
      final rows = await _client.from(_table).select().order('id').limit(1);
      if (rows.isEmpty) {
        throw StateError('Parking settings missing');
      }
      final row = rows.first;
      return ParkingSettingsDto.fromJson(row).toDomain();
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<ParkingSettings> patch(
    Map<String, dynamic> fields, {
    int? lotId,
    int? baseVersion,
  }) async {
    try {
      final lot = lotId ?? _lotId;
      // The header must match the filter: RLS reads `current_lot_id()` from
      // it, so a replay for another site would otherwise update 0 rows.
      final row = await updateVersioned(
        _client,
        _table,
        payload: fields,
        match: {'lot_id': lot},
        baseVersion: baseVersion,
        lotHeader: lot,
      );
      return ParkingSettingsDto.fromJson(row).toDomain();
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  int get _lotId {
    final lotId = _lots.activeLotId;
    if (lotId == null) {
      throw StateError('Select a parking lot first');
    }
    return lotId;
  }

  @override
  Future<ParkingSettings> uploadLogo(Uint8List bytes) async {
    try {
      final path = logoPathForLot(_lotId);
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: _contentType(bytes),
              upsert: true,
            ),
          );
      final row = await _client.rpc(
        'set_branding_logo',
        params: {'p_path': path},
      );
      return ParkingSettingsDto.fromJson(Map<String, dynamic>.from(row as Map))
          .toDomain();
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<ParkingSettings> uploadCover(Uint8List bytes) async {
    try {
      final path = coverPathForLot(_lotId);
      await _client.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: _contentType(bytes),
              upsert: true,
            ),
          );
      final row = await _client.rpc(
        'set_branding_cover',
        params: {'p_path': path},
      );
      return ParkingSettingsDto.fromJson(Map<String, dynamic>.from(row as Map))
          .toDomain();
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<String> resetLegalPolicy() async {
    try {
      final result = await _client.rpc('reset_legal_policy');
      return result as String;
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<RegionStatus> regionStatus() async {
    try {
      final row = await _client.rpc('lot_region_status');
      return regionStatusFromJson(Map<String, dynamic>.from(row as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<Uint8List> fetchLogo() async {
    try {
      return await _client.storage
          .from(_bucket)
          .download(logoPathForLot(_lotId));
    } catch (_) {
      // Missing/offline logo is not fatal: the repository falls back to null.
      throw const NetworkFailure('Logo unavailable');
    }
  }

  String _contentType(Uint8List bytes) =>
      bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8
      ? 'image/jpeg'
      : 'image/png';
}

/// Maps `lot_region_status()`; unknown or missing keys mean "not locked".
RegionStatus regionStatusFromJson(Map<String, dynamic> json) => RegionStatus(
  country: json['country'] as String? ?? 'CO',
  currency: json['currency'] as String? ?? 'COP',
  currencyLocked: json['currency_locked'] as bool? ?? false,
  lockReasons: [
    for (final reason in (json['lock_reasons'] as List<dynamic>? ?? const []))
      '$reason',
  ],
  fiscalEnabled: json['fiscal_enabled'] as bool? ?? false,
);

/// One logo object per lot, so uploading a site's logo never overwrites the
/// other site's branding.
String logoPathForLot(int lotId) => 'logo_$lotId';

String coverPathForLot(int lotId) => 'cover_$lotId';
