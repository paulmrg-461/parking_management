import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/widgets/error_state.dart';
import 'package:parking_management/core/widgets/skeleton.dart';
import 'package:parking_management/features/settings/application/branding_cubit.dart';
import 'package:parking_management/features/settings/application/settings_cubit.dart';
import 'package:parking_management/features/spots/application/load_spot_map_summary.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/check_out/domain/entities/slot_board.dart';
import 'package:parking_management/features/settings/presentation/settings_page.dart';
import 'package:parking_management/features/spots/domain/entities/parking_spot.dart';
import 'package:parking_management/features/spots/domain/repositories/spot_repository.dart';

import '../../../helpers/fake_settings_repository.dart';
import '../../../helpers/fake_spot_repository.dart';
import '../../../helpers/test_app.dart';

const _configured = ParkingSettings(
  name: 'Parqueadero Central',
  address: 'Cra 7 # 12-34',
  logoVersion: 1,
);

const _logoBytes = [1, 2, 3];

Future<void> pumpPage(
  WidgetTester tester, {
  required FakeParkingSettingsRepository repository,
  BrandingCubit? branding,
  Future<Uint8List?> Function()? pickLogo,
  Future<Uint8List?> Function()? pickCover,
  SpotRepository? spots,
}) async {
  // Tall viewport: the settings form (logo + 8 fields + save) must fit
  // without fighting ListView's lazy children while tapping.
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<SettingsCubit>(create: (_) => SettingsCubit(repository)),
        BlocProvider<BrandingCubit>.value(
          value: branding ?? BrandingCubit(repository),
        ),
      ],
      child: testApp(
        SettingsPage(
          pickLogo: pickLogo,
          pickCover: pickCover ?? () async => Uint8List.fromList(_logoBytes),
          spotMap: spots == null ? null : LoadSpotMapSummary(spots),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Success: saves the edited identity and confirms', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    await tester.enterText(
      find.byKey(const Key('settings_name')),
      'Parqueadero Sur',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(repository.settings.name, 'Parqueadero Sur');
    expect(find.text('Configuración guardada'), findsOneWidget);
  });

  testWidgets('Failure: a rejected save keeps the form and shows the error', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured)
      ..saveError = const ValidationFailure('name must not be empty');
    await pumpPage(tester, repository: repository);

    await tester.enterText(find.byKey(const Key('settings_name')), 'Nope');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('name must not be empty'), findsOneWidget);
    expect(find.text('Nope'), findsOneWidget);
  });

  testWidgets('Security: a failed logo upload leaves the branding untouched', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured)
      ..cached = _configured
      ..logoBytes = Uint8List.fromList(_logoBytes)
      ..logoError = const NetworkFailure('offline');
    final branding = BrandingCubit(repository);
    await branding.load();

    await pumpPage(
      tester,
      repository: repository,
      branding: branding,
      pickLogo: () async => Uint8List.fromList(const [9, 9]),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Elegir logo'));
    await tester.pumpAndSettle();

    expect(find.text('No hay conexión con el servidor'), findsOneWidget);
    expect(branding.state.logoOrNull, Uint8List.fromList(_logoBytes));
    expect(repository.logoBytes, Uint8List.fromList(_logoBytes));
  });

  testWidgets('Security: leaving with unsaved edits asks before discarding', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    await tester.enterText(
      find.byKey(const Key('settings_name')),
      'Parqueadero Sur',
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('¿Descartar cambios?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    // Still on the form with the edit intact and nothing saved.
    expect(find.byKey(const Key('settings_name')), findsOneWidget);
    expect(repository.settings.name, _configured.name);
  });

  testWidgets('Success: the space capacities are saved', (tester) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    await tester.enterText(
      find.byKey(const Key('settings_car_capacity')),
      '12',
    );
    await tester.enterText(
      find.byKey(const Key('settings_moto_capacity')),
      '5',
    );
    await tester.enterText(find.byKey(const Key('settings_key_capacity')), '3');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(repository.settings.carCapacity, 12);
    expect(repository.settings.motoCapacity, 5);
    expect(repository.settings.keyCapacity, 3);
  });

  testWidgets('Success: the public page cover can be uploaded', (tester) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);
    await tester.ensureVisible(find.byKey(const Key('settings_cover_pick')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('settings_cover_pick')));
    await tester.pumpAndSettle();

    expect(repository.settings.coverPath, 'cover_1');
  });

  testWidgets('Success: the reservation grace window is editable and saved', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const Key('settings_reservation_grace')),
          )
          .controller!
          .text,
      '15',
    );

    await tester.enterText(
      find.byKey(const Key('settings_reservation_grace')),
      '30',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(repository.settings.reservationGraceMinutes, 30);
  });

  testWidgets('Success: out-of-service spots are saved', (tester) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    await tester.enterText(
      find.byKey(const Key('settings_car_capacity')),
      '12',
    );
    await tester.enterText(
      find.byKey(const Key('settings_car_out_of_service')),
      '2',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(repository.settings.carCapacity, 12);
    expect(repository.settings.carOutOfService, 2);
  });

  testWidgets('Failure: out-of-service cannot exceed the capacity', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    await tester.enterText(find.byKey(const Key('settings_car_capacity')), '4');
    await tester.enterText(
      find.byKey(const Key('settings_car_out_of_service')),
      '5',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(
      find.text('No puede superar la capacidad configurada'),
      findsOneWidget,
    );
    expect(repository.settings.carOutOfService, 0);
  });

  testWidgets('Success: a drawn map replaces the out-of-service counters', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(
      tester,
      repository: repository,
      spots: FakeSpotRepository(const [
        ParkingSpot(id: 1, code: 'A1', group: SlotGroup.car, row: 0, col: 0),
        ParkingSpot(
          id: 2,
          code: 'A2',
          group: SlotGroup.car,
          row: 0,
          col: 1,
          active: false,
        ),
        ParkingSpot(id: 3, code: 'M1', group: SlotGroup.moto, row: 0, col: 0),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining('se controla en el mapa').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );

    expect(find.byKey(const Key('settings_car_out_of_service')), findsNothing);
    expect(find.textContaining('1 bahía(s) en mantenimiento'), findsOneWidget);
    expect(find.byKey(const Key('settings_car_capacity')), findsOneWidget);
  });

  testWidgets('Security: without a map the counters stay editable', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    expect(find.byKey(const Key('settings_car_out_of_service')), findsWidgets);
  });

  testWidgets('Success: the legal policy is edited and saved', (tester) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_legal_policy'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Nuevas políticas del parqueadero');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();

    expect(repository.settings.legalPolicy, 'Nuevas políticas del parqueadero');
  });

  testWidgets('Success: the default template can be restored', (tester) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final reset = find.byKey(const Key('settings_legal_reset'));
    await tester.scrollUntilVisible(
      reset,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();

    expect(find.text('Plantilla restaurada'), findsOneWidget);
    final field = tester.widget<TextFormField>(
      find.byKey(const Key('settings_legal_policy')),
    );
    expect(field.controller?.text, 'POLITICAS {{parking}}');
  });

  testWidgets('Success: the wide form offers a section index', (tester) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    expect(find.text('Identidad'), findsNWidgets(2));
    expect(find.text('Espacios y mapa'), findsNWidgets(2));

    await tester.tap(find.text('Espacios y mapa').first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings_car_capacity')), findsOneWidget);
  });

  testWidgets('Success: the minimum app version is saved', (tester) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_min_app_version'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, '1.4.2');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();
    expect(find.text('Confirmar cambios sensibles'), findsOneWidget);
    await tester.tap(find.text('Guardar de todos modos'));
    await tester.pumpAndSettle();

    expect(repository.settings.minAppVersion, '1.4.2');
  });

  testWidgets('Security: cancelling the sensitive confirmation saves nothing', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_min_app_version'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, '9.9.9');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    expect(repository.settings.minAppVersion, isEmpty);
  });

  testWidgets('Failure: an invalid form tells the user to fix the fields', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_min_app_version'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, 'v1');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pump();

    expect(
      find.text('Revisa los campos marcados antes de guardar'),
      findsOneWidget,
    );
  });

  testWidgets('Failure: an invalid minimum version is rejected', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_min_app_version'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, 'v1');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();

    expect(find.text('Usa el formato 1.4.2'), findsOneWidget);
    expect(repository.settings.minAppVersion, isEmpty);
  });

  testWidgets('Success: the site currency is changed and saved', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_currency'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dólar estadounidense (USD)').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar de todos modos'));
    await tester.pumpAndSettle();

    expect(repository.settings.currency, 'USD');
  });

  testWidgets('Success: the police quadrant is saved for emergencies', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_police_phone'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, '+57 300 111 2233');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();

    expect(repository.settings.policePhone, '+57 300 111 2233');
  });

  testWidgets('Failure: an invalid emergency number is rejected', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);

    final field = find.byKey(const Key('settings_police_phone'));
    await tester.scrollUntilVisible(
      field,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(field, '12');
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();

    expect(
      find.text('Escribe un número válido (3 a 15 dígitos)'),
      findsOneWidget,
    );
    expect(repository.settings.policePhone, isEmpty);
  });
  testWidgets('Failure: a failed load offers Reintentar and recovers', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured)
      ..loadError = const NetworkFailure('offline');
    await pumpPage(tester, repository: repository);

    expect(find.byType(ErrorState), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);

    repository.loadError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.byType(ErrorState), findsNothing);
    expect(find.byKey(const Key('settings_save')), findsOneWidget);
  });

  testWidgets('Loading: the first load paints a skeleton, not a spinner', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<SettingsCubit>(create: (_) => SettingsCubit(repository)),
          BlocProvider<BrandingCubit>.value(value: BrandingCubit(repository)),
        ],
        child: testApp(const SettingsPage()),
      ),
    );

    expect(find.byType(SkeletonPulse), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pumpAndSettle();
  });
  testWidgets('A11y: the whole form fits 360 dp with large text', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<SettingsCubit>(create: (_) => SettingsCubit(repository)),
          BlocProvider<BrandingCubit>.value(value: BrandingCubit(repository)),
        ],
        child: testApp(
          Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.6)),
              child: const SettingsPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (var step = 0; step < 24; step++) {
      expect(tester.takeException(), isNull, reason: 'overflow at step $step');
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -350));
      await tester.pump();
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Success: online payment fields explain their meaning', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(
      _configured.copyWith(onlinePaymentsEnabled: true),
    );
    await pumpPage(tester, repository: repository);
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_online_grace')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Minutos que tiene el cliente para salir después de pagar en línea.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Valor mínimo aceptado en línea, en la moneda de la sede.'),
      findsOneWidget,
    );
  });

  testWidgets('Failure: disabled online fields explain why they are locked', (
    tester,
  ) async {
    await pumpPage(
      tester,
      repository: FakeParkingSettingsRepository(_configured),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings_online_grace')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Activa los pagos en línea para editar estos valores.'),
      findsNWidgets(2),
    );
  });

  testWidgets('Success: unsaved changes appear and disappear reactively', (
    tester,
  ) async {
    final repository = FakeParkingSettingsRepository(_configured);
    await pumpPage(tester, repository: repository);
    expect(find.text('Cambios sin guardar'), findsNothing);

    final name = find.byKey(const Key('settings_name'));
    await tester.enterText(name, 'Parqueadero Nuevo');
    await tester.pumpAndSettle();
    expect(find.text('Cambios sin guardar'), findsOneWidget);

    await tester.enterText(name, 'Parqueadero Central');
    await tester.pumpAndSettle();
    expect(find.text('Cambios sin guardar'), findsNothing);

    await tester.enterText(name, 'Parqueadero Nuevo');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('settings_save')));
    await tester.pumpAndSettle();
    expect(find.text('Cambios sin guardar'), findsNothing);
    expect(repository.settings.name, 'Parqueadero Nuevo');
  });

  group('what the form was filled from', () {
    final name = find.byKey(const Key('settings_name'));
    final address = find.byKey(const Key('settings_address'));
    final save = find.byKey(const Key('settings_save'));

    testWidgets('Failure: a new logo does not mark the edits as saved', (
      tester,
    ) async {
      final repository = FakeParkingSettingsRepository(_configured);
      await pumpPage(
        tester,
        repository: repository,
        pickLogo: () async => Uint8List.fromList(_logoBytes),
      );
      await tester.enterText(name, 'Parqueadero Sur');
      await tester.tap(find.widgetWithText(FilledButton, 'Elegir logo'));
      await tester.pumpAndSettle();

      expect(find.text('Cambios sin guardar'), findsOneWidget);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(repository.settings.name, 'Parqueadero Sur');
    });

    testWidgets('Security: a save says which record was edited', (
      tester,
    ) async {
      final repository = FakeParkingSettingsRepository(
        _configured.copyWith(version: 3),
      );
      await pumpPage(tester, repository: repository);
      await tester.enterText(name, 'Parqueadero Sur');
      // Another admin saves and this page is refreshed with edits in it.
      repository.settings = repository.settings.copyWith(
        address: 'Calle 100',
        version: 4,
      );
      final context = tester.element(find.byType(SettingsPage));
      await context.read<SettingsCubit>().load();
      await tester.pumpAndSettle();

      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(repository.lastBase?.version, 3);
      expect(repository.lastBase?.address, 'Cra 7 # 12-34');
    });

    testWidgets('Success: a refresh without edits shows the new values', (
      tester,
    ) async {
      final repository = FakeParkingSettingsRepository(_configured);
      await pumpPage(tester, repository: repository);
      repository.settings = _configured.copyWith(address: 'Calle 100');

      final context = tester.element(find.byType(SettingsPage));
      await context.read<SettingsCubit>().load();
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextFormField>(address).controller!.text,
        'Calle 100',
      );
      expect(find.text('Cambios sin guardar'), findsNothing);
    });
  });
}
