import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/money/currency.dart';
import 'package:parking_management/core/money/money.dart';
import 'package:parking_management/core/region/country.dart';
import 'package:parking_management/core/region/lot_region.dart';
import 'package:parking_management/features/settings/application/branding_cubit.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';

import '../../../helpers/fake_settings_repository.dart';

const _configured = ParkingSettings(
  name: 'Parqueadero Central',
  address: 'Cra 7 # 12-34',
  logoVersion: 2,
);

void main() {
  late FakeParkingSettingsRepository repository;
  late BrandingCubit cubit;

  setUp(() {
    repository = FakeParkingSettingsRepository();
    cubit = BrandingCubit(repository);
  });

  tearDown(() => cubit.close());

  test(
    'Success: load seeds branding from the cache before any refresh',
    () async {
      repository
        ..cached = const ParkingSettings(name: 'Parqueadero Central')
        ..logoBytes = Uint8List.fromList(const [1, 2]);
      final emissions = <BrandingState>[];
      final subscription = cubit.stream.listen(emissions.add);

      await cubit.load();
      await subscription.cancel();

      expect(emissions.first, isA<BrandingLoaded>());
      expect(emissions.first.settingsOrNull?.name, 'Parqueadero Central');
      expect(emissions.first.logoOrNull, isNotNull);
    },
  );

  test('Success: loading settings configures the ambient currency', () async {
    addTearDown(() => Money.configure(Currency.cop));
    repository
      ..cached = const ParkingSettings(
        name: 'Parqueadero Central',
        currency: 'USD',
      )
      ..settings = _configured.copyWith(currency: 'USD');

    await cubit.load();

    expect(Money.currency, Currency.usd);
  });

  test('Success: a Brazilian lot configures BRL and the BR region', () async {
    addTearDown(() {
      Money.configure(Currency.cop);
      LotRegion.configure(Country.co);
    });
    repository
      ..cached = const ParkingSettings(
        name: 'Estacionamento',
        currency: 'BRL',
        country: 'BR',
      )
      ..settings = _configured.copyWith(currency: 'BRL', country: 'BR');

    await cubit.load();

    expect(Money.currency, Currency.brl);
    expect(LotRegion.country, Country.br);
  });

  test('Security: an unknown currency code falls back to COP', () async {
    addTearDown(() => Money.configure(Currency.cop));
    repository
      ..cached = const ParkingSettings(
        name: 'Parqueadero Central',
        currency: 'EUR',
      )
      ..settings = _configured.copyWith(currency: 'EUR');

    await cubit.load();

    expect(Money.currency, Currency.cop);
  });

  test('Success: load refreshes branding from the backend', () async {
    repository
      ..settings = _configured
      ..logoBytes = Uint8List.fromList(const [9, 9]);

    await cubit.load();

    final loaded = cubit.state as BrandingLoaded;
    expect(loaded.settings, _configured);
    expect(loaded.logo, Uint8List.fromList(const [9, 9]));
  });

  test(
    'Success: an unconfigured record keeps the localized fallback',
    () async {
      await cubit.load();

      expect(cubit.state, isA<BrandingInitial>());
      expect(cubit.state.settingsOrNull, isNull);
    },
  );

  test('Failure: an offline first run keeps the initial state', () async {
    repository.loadError = const NetworkFailure('offline');

    await cubit.load();

    expect(cubit.state, isA<BrandingInitial>());
  });

  test('Success: a lot switch reloads the other site branding', () async {
    repository.settings = const ParkingSettings(name: 'Sede Norte');
    await cubit.load();
    expect(cubit.state.settingsOrNull?.name, 'Sede Norte');

    // The repository now resolves the newly selected lot.
    repository
      ..settings = const ParkingSettings(name: 'Sede Sur')
      ..cached = const ParkingSettings(name: 'Sede Sur');
    await cubit.load();

    expect(cubit.state.settingsOrNull?.name, 'Sede Sur');
  });

  test('Security: a late answer never brings back the previous lot', () async {
    final slow = _SlowRepository();
    final branding = BrandingCubit(slow);
    addTearDown(branding.close);
    addTearDown(() => Money.configure(Currency.cop));

    final first = branding.load();
    await pumpEventQueue();
    final second = branding.load();
    await pumpEventQueue();
    slow.answers[1].complete(const ParkingSettings(name: 'Sede Sur'));
    await second;
    slow.answers[0].complete(
      const ParkingSettings(name: 'Sede Norte', currency: 'USD'),
    );
    await first;

    expect(branding.state.settingsOrNull?.name, 'Sede Sur');
    expect(Money.currency, Currency.cop);
  });

  group('lot switch', () {
    tearDown(() => Money.configure(Currency.cop));

    test(
      'Failure: switching to an uncached lot while offline resets to COP',
      () async {
        repository
          ..cached = _configured.copyWith(currency: 'USD')
          ..settings = _configured.copyWith(currency: 'USD');
        await cubit.load();
        expect(Money.currency, Currency.usd);

        repository
          ..cached = null
          ..loadError = const NetworkFailure('offline');
        await cubit.load();

        expect(cubit.state, const BrandingInitial());
        expect(Money.currency, Currency.cop);
      },
    );

    test(
      'Security: an unconfigured lot never keeps the previous lot branding',
      () async {
        repository
          ..cached = _configured.copyWith(currency: 'USD')
          ..settings = _configured.copyWith(currency: 'USD');
        await cubit.load();

        repository
          ..cached = null
          ..settings = ParkingSettings.defaults();
        await cubit.load();

        expect(cubit.state.settingsOrNull, isNull);
        expect(Money.currency, Currency.cop);
      },
    );

    test('Success: switching to a configured lot shows its branding', () async {
      repository
        ..cached = null
        ..settings = _configured.copyWith(name: 'Lot Two', currency: 'USD');

      await cubit.load();

      expect(cubit.state.settingsOrNull?.name, 'Lot Two');
      expect(Money.currency, Currency.usd);
    });
  });
}

class _SlowRepository extends FakeParkingSettingsRepository {
  final answers = <Completer<ParkingSettings>>[];

  @override
  Future<ParkingSettings> load() {
    answers.add(Completer());
    return answers.last.future;
  }
}
