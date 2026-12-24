import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/lot/lot_context.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/core/widgets/error_banner.dart';
import 'package:parking_management/core/widgets/skeleton.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/lots/application/effective_role_cubit.dart';
import 'package:parking_management/features/lots/application/lots_cubit.dart';
import 'package:parking_management/features/settings/application/booking_protection_cubit.dart';
import 'package:parking_management/features/settings/application/branding_cubit.dart';
import 'package:parking_management/features/settings/application/settings_cubit.dart';
import 'package:parking_management/features/settings/domain/entities/booking_protection.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/settings/presentation/settings_page.dart';
import 'package:parking_management/features/settings/presentation/widgets/settings_booking_protection.dart';

import '../../../helpers/app_harness.dart';
import '../../../helpers/effective_role_harness.dart';
import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_booking_protection_repository.dart';
import '../../../helpers/fake_key_value_store.dart';
import '../../../helpers/fake_lots_repository.dart';
import '../../../helpers/fake_settings_repository.dart';
import '../../../helpers/test_app.dart';

const _captcha = Key('settings_booking_captcha');
const _limit = Key('settings_booking_limit');
const _save = Key('settings_booking_save');
const _missingKey = Key('settings_booking_missing_key');
const _missingSecret = Key('settings_booking_missing_secret');

Future<void> _pump(
  WidgetTester tester,
  FakeBookingProtectionRepository repository, {
  bool configured = true,
  String lotRole = 'admin',
  Widget child = const Scaffold(
    body: SingleChildScrollView(child: SettingsBookingProtection()),
  ),
  Size size = const Size(800, 3200),
  double textScale = 1,
  bool settle = true,
  LotsCubit? lots,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  // The profile role is always admin: only the role in the lot may count.
  final auth = AuthCubit(
    FakeAuthRepository(sessionToRestore: sessionFor(UserRole.admin)),
  );
  addTearDown(auth.close);
  await auth.restore();
  final roles = await effectiveRolesFor(auth, lotRole: lotRole);
  final settings = FakeParkingSettingsRepository(
    const ParkingSettings(name: 'Parqueadero Central'),
  );
  await tester.pumpWidget(
    MultiBlocProvider(
      providers: [
        BlocProvider<EffectiveRoleCubit>.value(value: roles),
        if (lots != null) BlocProvider<LotsCubit>.value(value: lots),
        BlocProvider<SettingsCubit>(create: (_) => SettingsCubit(settings)),
        BlocProvider<BrandingCubit>(create: (_) => BrandingCubit(settings)),
        BlocProvider<BookingProtectionCubit>(
          create: (_) =>
              BookingProtectionCubit(repository, captchaConfigured: configured),
        ),
      ],
      child: testApp(child),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  }
}

SwitchListTile _switch(WidgetTester tester) =>
    tester.widget<SwitchListTile>(find.byKey(_captcha));

ButtonStyleButton _button(WidgetTester tester) =>
    tester.widget<ButtonStyleButton>(find.byKey(_save));

void main() {
  testWidgets('Success: changing the ceiling saves it and confirms', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository();
    await _pump(tester, repository);
    expect(_button(tester).onPressed, isNull, reason: 'nothing to save yet');

    await tester.enterText(find.byKey(_limit), '45');
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(repository.stored?.hourlyLimit, 45);
    expect(find.text('Protección de reservas guardada'), findsOneWidget);
  });

  testWidgets('Success: enabling the captcha asks first', (tester) async {
    final repository = FakeBookingProtectionRepository();
    await _pump(tester, repository);

    await tester.tap(find.byKey(_captcha));
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();
    expect(find.textContaining('TURNSTILE_SECRET_KEY'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repository.saves, isEmpty);
    expect(_switch(tester).value, isTrue, reason: 'the edit is kept');

    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Activar captcha'));
    await tester.pumpAndSettle();
    expect(repository.stored?.captcha, isTrue);
  });

  testWidgets('Security: no site key disables the switch and says why', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository();
    await _pump(tester, repository, configured: false);

    expect(_switch(tester).onChanged, isNull);
    expect(find.byKey(_missingKey), findsOneWidget);
    expect(find.textContaining('TURNSTILE_SITE_KEY'), findsOneWidget);

    await tester.enterText(find.byKey(_limit), '45');
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();
    expect(
      repository.stored?.hourlyLimit,
      45,
      reason: 'the ceiling still works',
    );
  });

  testWidgets('Security: no site key still lets the captcha be turned off', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository(
      const BookingProtection(lotId: 1, captcha: true, hourlyLimit: 20),
    );
    await _pump(tester, repository, configured: false);

    await tester.tap(find.byKey(_captcha));
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(repository.stored?.captcha, isFalse);
  });

  testWidgets('Success: a server with the secret needs no confirmation', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository()
      ..server = CaptchaServer.ready;
    await _pump(tester, repository);

    await tester.tap(find.byKey(_captcha));
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(repository.stored?.captcha, isTrue);
  });

  testWidgets('Security: a server without the secret blocks it and says why', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository()
      ..server = CaptchaServer.missing;
    await _pump(tester, repository);

    expect(_switch(tester).onChanged, isNull);
    expect(find.byKey(_missingSecret), findsOneWidget);
    expect(find.textContaining('TURNSTILE_SECRET_KEY'), findsOneWidget);
  });

  testWidgets('Security: a captcha the server cannot check can be turned off', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository(
      const BookingProtection(lotId: 1, captcha: true, hourlyLimit: 20),
    )..server = CaptchaServer.missing;
    await _pump(tester, repository);
    expect(find.byType(ErrorBanner), findsOneWidget);

    await tester.tap(find.byKey(_captcha));
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(repository.stored?.captcha, isFalse);
  });

  for (final captcha in [true, false]) {
    testWidgets('A11y: no secret fits 360 dp at scale 2 (on: $captcha)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        FakeBookingProtectionRepository(
          BookingProtection(lotId: 1, captcha: captcha, hourlyLimit: 20),
        )..server = CaptchaServer.missing,
        size: const Size(360, 1600),
        textScale: 2,
      );

      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });
  }

  testWidgets('Security: an operator of the lot never sees or loads it', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository();
    await _pump(tester, repository, lotRole: 'operator');

    expect(find.byKey(_captcha), findsNothing);
    expect(find.text('Protección de reservas web'), findsNothing);
    expect(repository.loads, 0);
  });

  testWidgets('Security: switching lots loads the values of the new lot', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository();
    final lots = LotsCubit(
      FakeLotsRepository([
        sampleLot(role: 'admin'),
        sampleLot(id: 2, role: 'admin'),
      ]),
      LotContext(FakeKeyValueStore(), LotSession()),
    );
    addTearDown(lots.close);
    await lots.load();
    await _pump(tester, repository, lots: lots);
    await tester.enterText(find.byKey(_limit), '45');
    await tester.pump();

    repository.stored = const BookingProtection(
      lotId: 2,
      captcha: false,
      hourlyLimit: 7,
    );
    await lots.select(2);
    await tester.pumpAndSettle();

    expect(repository.loads, 2);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('45'), findsNothing);
  });

  testWidgets('Failure: a ceiling out of 1..1000 is flagged inline', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository();
    await _pump(tester, repository);

    await tester.enterText(find.byKey(_limit), '1001');
    await tester.pump();

    expect(find.text('Escribe un número entre 1 y 1000'), findsOneWidget);
    expect(_button(tester).onPressed, isNull);
  });

  testWidgets('Failure: a failed save keeps the entered values', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository()
      ..saveError = const NetworkFailure('offline');
    await _pump(tester, repository);

    await tester.enterText(find.byKey(_limit), '45');
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pumpAndSettle();

    expect(find.text('No hay conexión con el servidor'), findsOneWidget);
    expect(find.text('45'), findsOneWidget);
    expect(_button(tester).onPressed, isNotNull);
  });

  testWidgets('Failure: the form is locked while a save is running', (
    tester,
  ) async {
    final repository = FakeBookingProtectionRepository()
      ..saveGate = Completer<void>();
    await _pump(tester, repository);

    await tester.enterText(find.byKey(_limit), '45');
    await tester.pump();
    await tester.tap(find.byKey(_save));
    await tester.pump();
    await tester.tap(find.byKey(_save), warnIfMissed: false);
    await tester.pump();

    expect(_button(tester).onPressed, isNull);
    expect(_switch(tester).onChanged, isNull);
    expect(tester.widget<TextField>(find.byKey(_limit)).enabled, isFalse);
    repository.saveGate!.complete();
    await tester.pumpAndSettle();
    expect(repository.saves, hasLength(1));
  });

  testWidgets('Success: loading shows a skeleton', (tester) async {
    await _pump(tester, FakeBookingProtectionRepository(), settle: false);

    expect(find.byType(SkeletonPulse), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(SkeletonPulse), findsNothing);
  });

  testWidgets('Failure: a load error offers a retry', (tester) async {
    final repository = FakeBookingProtectionRepository()
      ..loadError = const NetworkFailure('offline');
    await _pump(tester, repository);
    expect(find.text('No hay conexión con el servidor'), findsOneWidget);

    repository.loadError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.byKey(_captcha), findsOneWidget);
  });

  testWidgets('Failure: a lot without settings shows the empty state', (
    tester,
  ) async {
    await _pump(tester, FakeBookingProtectionRepository(null));

    expect(find.byKey(const Key('settings_booking_empty')), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });

  for (final configured in [true, false]) {
    testWidgets('A11y: targets, labels, contrast (key: $configured)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        FakeBookingProtectionRepository(),
        configured: configured,
      );

      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });

    testWidgets('A11y: 360 dp at text scale 2 fits (key: $configured)', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeBookingProtectionRepository(
          BookingProtection(lotId: 1, captcha: !configured, hourlyLimit: 20),
        ),
        configured: configured,
        size: const Size(360, 800),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);

      await tester.enterText(find.byKey(_limit), '5000');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  group('inside the settings page', () {
    testWidgets('Success: the section sits in the form for an admin', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeBookingProtectionRepository(),
        child: const SettingsPage(),
      );

      expect(find.byKey(_captcha), findsOneWidget);
      // Section title plus its chip in the wide index.
      expect(find.text('Protección de reservas web'), findsNWidgets(2));
    });

    testWidgets('Security: an operator gets neither section nor chip', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeBookingProtectionRepository(),
        lotRole: 'operator',
        child: const SettingsPage(),
      );

      expect(find.text('Protección de reservas web'), findsNothing);
    });

    testWidgets('Security: leaving with an unsaved ceiling asks first', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeBookingProtectionRepository(),
        child: const SettingsPage(),
      );

      await tester.enterText(find.byKey(_limit), '45');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('¿Descartar cambios?'), findsOneWidget);
    });

    testWidgets('Success: a draft survives scrolling out of view', (
      tester,
    ) async {
      final repository = FakeBookingProtectionRepository();
      await _pump(
        tester,
        repository,
        child: const SettingsPage(),
        size: const Size(360, 700),
      );
      final list = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(_limit),
        300,
        scrollable: list,
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(_limit), '45');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.drag(list, const Offset(0, 6000));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(_limit),
        300,
        scrollable: list,
      );

      expect(find.text('45'), findsOneWidget);
      expect(repository.loads, 1);
    });
  });
}
