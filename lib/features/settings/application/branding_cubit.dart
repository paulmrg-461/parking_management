import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/money/currency.dart';
import '../../../core/money/money.dart';
import '../../../core/region/country.dart';
import '../../../core/region/lot_region.dart';
import '../domain/entities/parking_settings.dart';
import '../domain/repositories/parking_settings_repository.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class BrandingState extends Equatable {
  const BrandingState();

  /// Settings to render, or `null` before anything has synced: callers fall
  /// back to the localized default / generic icon.
  ParkingSettings? get settingsOrNull => null;

  /// Cached logo bytes for the current [ParkingSettings.logoVersion].
  Uint8List? get logoOrNull => null;

  /// The configured parking name, or [l10n]'s default while unconfigured.
  String titleFor(AppLocalizations l10n) {
    final name = settingsOrNull?.name.trim() ?? '';
    final unset =
        settingsOrNull == null || settingsOrNull == ParkingSettings.defaults();
    return unset || name.isEmpty ? l10n.appTitle : name;
  }

  @override
  List<Object?> get props => const [];
}

final class BrandingInitial extends BrandingState {
  const BrandingInitial();
}

final class BrandingLoaded extends BrandingState {
  const BrandingLoaded(this.settings, {this.logo});

  final ParkingSettings settings;
  final Uint8List? logo;

  @override
  ParkingSettings get settingsOrNull => settings;

  @override
  Uint8List? get logoOrNull => logo;

  @override
  List<Object?> get props => [settings, logo];
}

/// Root-level branding state: seeded from Hive at startup, refreshed from
/// the backend when online. Never fails: a broken refresh keeps whatever is
/// already on screen for the active lot (a lot with nothing cached resets to
/// the unconfigured state and the default currency). An all-defaults record behaves like "unconfigured"
/// so first runs keep rendering the localized fallback.
class BrandingCubit extends ResilientCubit<BrandingState> {
  BrandingCubit(this._repository) : super(const BrandingInitial());

  final ParkingSettingsRepository _repository;

  /// The newest call wins: a slow answer for the previous lot must not put its
  /// name and currency back.
  int _request = 0;

  Future<void> load() async {
    final request = ++_request;
    final cached = await _repository.loadCached();
    if (request != _request) {
      return;
    }
    if (_isConfigured(cached)) {
      await _show(cached!, request);
    } else {
      _reset();
    }
    try {
      final fresh = await _repository.load();
      if (request == _request && _isConfigured(fresh)) {
        await _show(fresh, request);
      }
    } on Failure {
      // Keep whatever is on screen (this lot's seed or the reset state).
    }
  }

  bool _isConfigured(ParkingSettings? settings) =>
      settings != null && settings != ParkingSettings.defaults();

  Future<void> _show(ParkingSettings settings, int request) async {
    Money.configure(Currency.fromCode(settings.currency));
    LotRegion.configure(Country.fromCode(settings.country));
    final logo = await _repository.loadLogo(settings.logoVersion);
    if (request == _request) {
      emit(BrandingLoaded(settings, logo: logo));
    }
  }

  /// Nothing is known for the active lot (first run or a lot switch): never
  /// keep the previous lot's name, logo or currency on screen.
  void _reset() {
    Money.configure(Currency.cop);
    LotRegion.configure(Country.co);
    emit(const BrandingInitial());
  }
}
