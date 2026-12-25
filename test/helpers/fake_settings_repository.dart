import 'dart:typed_data';

import 'package:parking_management/core/error/failure.dart';

import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/settings/domain/entities/region_status.dart';
import 'package:parking_management/features/settings/domain/repositories/parking_settings_repository.dart';

/// In-memory port fake for [SettingsCubit] tests.
class FakeParkingSettingsRepository implements ParkingSettingsRepository {
  FakeParkingSettingsRepository([ParkingSettings? initial])
    : settings = initial ?? ParkingSettings.defaults();

  ParkingSettings settings;
  ParkingSettings? cached;
  Uint8List? logoBytes;
  ParkingSettings? lastBase;
  Failure? loadError;
  Failure? saveError;
  Failure? logoError;
  RegionStatus region = const RegionStatus(country: 'CO', currency: 'COP');
  Failure? regionError;

  @override
  Future<RegionStatus> regionStatus() async {
    final error = regionError;
    if (error != null) {
      throw error;
    }
    return region;
  }

  @override
  Future<ParkingSettings> load() async {
    final error = loadError;
    if (error != null) {
      throw error;
    }
    return settings;
  }

  @override
  Future<ParkingSettings?> loadCached() async => cached;

  @override
  Future<ParkingSettings> save(
    ParkingSettings next, {
    ParkingSettings? base,
  }) async {
    lastBase = base;
    final error = saveError;
    if (error != null) {
      throw error;
    }
    settings = next;
    cached = next;
    return next;
  }

  @override
  Future<Uint8List?> loadLogo(int version) async =>
      version == settings.logoVersion ? logoBytes : null;

  String defaultPolicy = 'POLITICAS {{parking}}';
  Failure? resetError;

  @override
  Future<String> resetLegalPolicy() async {
    final error = resetError;
    if (error != null) {
      throw error;
    }
    return defaultPolicy;
  }

  @override
  Future<ParkingSettings> uploadCover(Uint8List bytes) async {
    final error = logoError;
    if (error != null) {
      throw error;
    }
    settings = settings.copyWith(coverPath: 'cover_1', coverVersion: 1);
    return settings;
  }

  @override
  Future<ParkingSettings> uploadLogo(Uint8List bytes) async {
    final error = logoError;
    if (error != null) {
      throw error;
    }
    logoBytes = bytes;
    settings = settings.copyWith(logoVersion: settings.logoVersion + 1);
    cached = settings;
    return settings;
  }
}
