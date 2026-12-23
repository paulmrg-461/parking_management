import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/money/currency.dart';
import 'package:parking_management/core/region/country.dart';
import 'package:parking_management/features/settings/application/branding_cubit.dart';
import 'package:parking_management/features/settings/application/settings_cubit.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/settings/domain/entities/region_status.dart';
import 'package:parking_management/features/settings/presentation/settings_page.dart';

import '../../../helpers/fake_settings_repository.dart';
import '../../../helpers/test_app.dart';

const _colombian = ParkingSettings(
  name: 'Parqueadero Central',
  onlinePaymentsEnabled: true,
);

Future<void> _pump(
  WidgetTester tester,
  FakeParkingSettingsRepository repo,
) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>(create: (_) => SettingsCubit(repo)),
        BlocProvider<BrandingCubit>.value(value: BrandingCubit(repo)),
      ],
      child: testApp(const SettingsPage()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String key, String option) async {
  final field = find.byKey(Key(key));
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('settings_save')));
  await tester.pumpAndSettle();
  final confirm = find.text('Guardar de todos modos');
  if (confirm.evaluate().isNotEmpty) {
    await tester.tap(confirm);
    await tester.pumpAndSettle();
  }
}

DropdownButtonFormField<T> _dropdown<T>(WidgetTester tester, String key) =>
    tester.widget<DropdownButtonFormField<T>>(find.byKey(Key(key)));

void main() {
  testWidgets(
    'Success: picking Brazil proposes BRL and turns off online payments',
    (tester) async {
      final repo = FakeParkingSettingsRepository(_colombian);
      await _pump(tester, repo);

      await _pick(tester, 'settings_country', 'Brasil');
      final online = tester.widget<SwitchListTile>(
        find.byKey(const Key('settings_online_enabled')),
      );
      expect(online.value, isFalse);
      expect(online.onChanged, isNull);
      await _save(tester);

      expect(repo.settings.country, 'BR');
      expect(repo.settings.currency, 'BRL');
      expect(repo.settings.onlinePaymentsEnabled, isFalse);
    },
  );

  testWidgets(
    'Failure: a locked currency stays put and the page explains why',
    (tester) async {
      final repo = FakeParkingSettingsRepository(_colombian)
        ..region = const RegionStatus(
          country: 'CO',
          currency: 'COP',
          currencyLocked: true,
          lockReasons: ['tariffs', 'shifts'],
        );
      await _pump(tester, repo);

      expect(
        _dropdown<Currency>(tester, 'settings_currency').onChanged,
        isNull,
      );
      expect(
        find.textContaining('la sede ya tiene tarifas, turnos de caja'),
        findsOneWidget,
      );
      await _pick(tester, 'settings_country', 'Estados Unidos');
      await _save(tester);

      expect(repo.settings.country, 'US');
      expect(repo.settings.currency, 'COP');
    },
  );

  testWidgets('Security: offline, neither country nor currency can change', (
    tester,
  ) async {
    final repo = FakeParkingSettingsRepository(_colombian)
      ..regionError = const NetworkFailure('offline');
    await _pump(tester, repo);

    expect(_dropdown<Country>(tester, 'settings_country').onChanged, isNull);
    expect(_dropdown<Currency>(tester, 'settings_currency').onChanged, isNull);
    expect(
      find.text('Conéctate para cambiar el país o la moneda.'),
      findsOneWidget,
    );
  });

  testWidgets('Security: invoicing on blocks leaving Colombia', (tester) async {
    final repo = FakeParkingSettingsRepository(_colombian)
      ..region = const RegionStatus(
        country: 'CO',
        currency: 'COP',
        fiscalEnabled: true,
      );
    await _pump(tester, repo);

    expect(_dropdown<Country>(tester, 'settings_country').onChanged, isNull);
    expect(find.byKey(const Key('settings_region_note')), findsOneWidget);
  });

  testWidgets('Success: the time zone is saved after confirming', (
    tester,
  ) async {
    final repo = FakeParkingSettingsRepository(
      const ParkingSettings(
        name: 'Manaus',
        country: 'BR',
        currency: 'BRL',
        businessTimezone: 'America/Sao_Paulo',
      ),
    );
    await _pump(tester, repo);

    await _pick(tester, 'settings_timezone', 'Manaus (America)');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('hora de corte del día'), findsOneWidget);
    await tester.tap(find.text('Guardar de todos modos'));
    await tester.pumpAndSettle();

    expect(repo.settings.businessTimezone, 'America/Manaus');
  });

  testWidgets('Success: a new country moves only a default time zone', (
    tester,
  ) async {
    final repo = FakeParkingSettingsRepository(
      const ParkingSettings(name: 'A', businessTimezone: 'America/Bogota'),
    );
    await _pump(tester, repo);
    await _pick(tester, 'settings_country', 'Brasil');
    await _save(tester);
    expect(repo.settings.businessTimezone, 'America/Sao_Paulo');

    await _pick(tester, 'settings_timezone', 'Manaus (America)');
    await _pick(tester, 'settings_country', 'Estados Unidos');
    await _save(tester);
    expect(repo.settings.businessTimezone, 'America/Manaus');
  });

  testWidgets('Security: offline, the time zone cannot change', (tester) async {
    final repo = FakeParkingSettingsRepository(_colombian)
      ..regionError = const NetworkFailure('offline');
    await _pump(tester, repo);

    expect(_dropdown<String>(tester, 'settings_timezone').onChanged, isNull);
  });

  test('Security: an unknown zone is never written back', () {
    expect(
      const ParkingSettings().toPayload().containsKey('business_timezone'),
      isFalse,
    );
  });
}
