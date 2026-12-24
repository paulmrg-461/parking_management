import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/public_booking/application/public_booking_cubit.dart';
import 'package:parking_management/features/public_booking/domain/entities/public_booking.dart';
import 'package:parking_management/features/public_booking/presentation/captcha/captcha_request.dart';
import 'package:parking_management/features/public_booking/presentation/public_booking_page.dart';
import 'package:parking_management/features/public_booking/presentation/widgets/booking_category_card.dart';

import '../../../helpers/fake_public_booking_repository.dart';
import '../../../helpers/test_app.dart';

const _unavailable =
    'El servidor no está disponible. Intenta de nuevo en un momento';

Future<FakePublicBookingRepository> _pump(
  WidgetTester tester, {
  FakePublicBookingRepository? repository,
  Size size = const Size(800, 1400),
  Duration? refreshInterval,
  String captchaSiteKey = '',
  CaptchaBuilder? captchaBuilder,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo =
      repository ??
      (FakePublicBookingRepository()
        ..availabilityToReturn = sampleAvailability());
  final cubit = PublicBookingCubit(repo);
  addTearDown(cubit.close);
  await tester.pumpWidget(
    testApp(
      BlocProvider<PublicBookingCubit>.value(
        value: cubit,
        child: PublicBookingPage(
          lotId: 1,
          refreshInterval: refreshInterval,
          captchaSiteKey: captchaSiteKey,
          captchaBuilder: captchaBuilder,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

/// Stands in for the Turnstile iframe: three buttons drive the callbacks the
/// real widget fires, and [builds] counts how many times it was re-rendered.
class _FakeCaptcha {
  int builds = 0;
  String? lastSiteKey;
  String token = 'token-1';

  Widget build(BuildContext context, CaptchaRequest request) =>
      _FakeCaptchaView(fake: this, request: request);
}

class _FakeCaptchaView extends StatefulWidget {
  const _FakeCaptchaView({required this.fake, required this.request});

  final _FakeCaptcha fake;
  final CaptchaRequest request;

  @override
  State<_FakeCaptchaView> createState() => _FakeCaptchaViewState();
}

class _FakeCaptchaViewState extends State<_FakeCaptchaView> {
  @override
  void initState() {
    super.initState();
    widget.fake.builds++;
    widget.fake.lastSiteKey = widget.request.siteKey;
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      TextButton(
        onPressed: () => widget.request.onToken(widget.fake.token),
        child: const Text('solve'),
      ),
      TextButton(
        onPressed: widget.request.onExpired,
        child: const Text('expire'),
      ),
      TextButton(onPressed: widget.request.onError, child: const Text('fail')),
    ],
  );
}

Future<void> _fillForm(WidgetTester tester) async {
  await tester.tap(find.text('Car'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).at(0), 'ABC123');
  await tester.enterText(find.byType(TextField).at(1), '3001112233');
  await tester.enterText(find.byType(TextField).at(2), 'Ana');
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

const _captchaPending = 'Completa la verificación de seguridad para reservar.';
const _captchaExpired = 'La verificación venció. Complétala de nuevo.';
const _captchaFailed =
    'No pudimos verificar que eres una persona. Inténtalo de nuevo.';

void main() {
  group('captcha', () {
    testWidgets('Success: without a site key the form has no captcha', (
      tester,
    ) async {
      final captcha = _FakeCaptcha();
      final repository = await _pump(tester, captchaBuilder: captcha.build);

      expect(find.text('Verificación de seguridad'), findsNothing);
      expect(captcha.builds, 0);
      await _fillForm(tester);
      await _tap(tester, 'Reservar espacio');

      expect(repository.reserveCalls, 1);
      expect(repository.lastCaptchaToken, isNull);
    });

    testWidgets('Success: a solved captcha travels with the booking', (
      tester,
    ) async {
      final captcha = _FakeCaptcha();
      final repository = await _pump(
        tester,
        captchaSiteKey: 'site-key',
        captchaBuilder: captcha.build,
      );

      expect(find.text('Verificación de seguridad'), findsOneWidget);
      expect(captcha.lastSiteKey, 'site-key');
      await _fillForm(tester);
      await _tap(tester, 'solve');
      await _tap(tester, 'Reservar espacio');

      expect(repository.reserveCalls, 1);
      expect(repository.lastCaptchaToken, 'token-1');
      expect(find.text('¡Reserva confirmada!'), findsOneWidget);
    });

    testWidgets('Security: the form does not submit without a token', (
      tester,
    ) async {
      final captcha = _FakeCaptcha();
      final repository = await _pump(
        tester,
        captchaSiteKey: 'site-key',
        captchaBuilder: captcha.build,
      );

      await _fillForm(tester);
      await _tap(tester, 'Reservar espacio');

      expect(repository.reserveCalls, 0);
      expect(find.text(_captchaPending), findsOneWidget);
    });

    testWidgets('Failure: an expired token blocks the submit until retried', (
      tester,
    ) async {
      final captcha = _FakeCaptcha();
      final repository = await _pump(
        tester,
        captchaSiteKey: 'site-key',
        captchaBuilder: captcha.build,
      );

      await _fillForm(tester);
      await _tap(tester, 'solve');
      await _tap(tester, 'expire');

      expect(find.text(_captchaExpired), findsOneWidget);
      await _tap(tester, 'Reservar espacio');
      expect(repository.reserveCalls, 0);

      // Retry renders a fresh challenge and clears the message.
      await _tap(tester, 'Reintentar');
      expect(captcha.builds, 2);
      expect(find.text(_captchaExpired), findsNothing);
      captcha.token = 'token-2';
      await _tap(tester, 'solve');
      await _tap(tester, 'Reservar espacio');

      expect(repository.reserveCalls, 1);
      expect(repository.lastCaptchaToken, 'token-2');
    });

    testWidgets('Failure: a widget error explains itself and offers a retry', (
      tester,
    ) async {
      final captcha = _FakeCaptcha();
      await _pump(
        tester,
        captchaSiteKey: 'site-key',
        captchaBuilder: captcha.build,
      );

      await _tap(tester, 'fail');

      expect(find.text(_captchaFailed), findsOneWidget);
      await _tap(tester, 'Reintentar');
      expect(captcha.builds, 2);
      expect(find.text(_captchaFailed), findsNothing);
    });

    testWidgets(
      'Security: a token the server rejects is discarded, not reused',
      (tester) async {
        final captcha = _FakeCaptcha();
        final repository = FakePublicBookingRepository()
          ..availabilityToReturn = sampleAvailability()
          ..reserveError = const ValidationFailure(
            'CaptchaFailedError',
            'CaptchaFailedError',
          );
        await _pump(
          tester,
          repository: repository,
          captchaSiteKey: 'site-key',
          captchaBuilder: captcha.build,
        );

        await _fillForm(tester);
        await _tap(tester, 'solve');
        await _tap(tester, 'Reservar espacio');

        expect(repository.reserveCalls, 1);
        expect(find.text(_captchaFailed), findsOneWidget);
        // Tokens are single use: a new challenge is rendered and the old
        // token cannot be sent again.
        expect(captcha.builds, 2);
        await _tap(tester, 'Reservar espacio');
        expect(repository.reserveCalls, 1);
        expect(find.text(_captchaPending), findsOneWidget);
      },
    );

    testWidgets('Failure: a server-side expiry asks to solve it again', (
      tester,
    ) async {
      final captcha = _FakeCaptcha();
      final repository = FakePublicBookingRepository()
        ..availabilityToReturn = sampleAvailability()
        ..reserveError = const ValidationFailure(
          'CaptchaExpiredError',
          'CaptchaExpiredError',
        );
      await _pump(
        tester,
        repository: repository,
        captchaSiteKey: 'site-key',
        captchaBuilder: captcha.build,
      );

      await _fillForm(tester);
      await _tap(tester, 'solve');
      await _tap(tester, 'Reservar espacio');

      expect(find.text(_captchaExpired), findsOneWidget);
    });

    testWidgets('Failure: a lot that demands a captcha explains the refusal', (
      tester,
    ) async {
      final repository = FakePublicBookingRepository()
        ..availabilityToReturn = sampleAvailability()
        ..reserveError = const ValidationFailure(
          'CaptchaRequiredError',
          'CaptchaRequiredError',
        );
      await _pump(tester, repository: repository);

      await _fillForm(tester);
      await _tap(tester, 'Reservar espacio');

      expect(
        find.textContaining('pide una verificación de seguridad'),
        findsOneWidget,
      );
    });

    testWidgets('Failure: a throttled lot shows a friendly message', (
      tester,
    ) async {
      final repository = FakePublicBookingRepository()
        ..availabilityToReturn = sampleAvailability()
        ..reserveError = const ValidationFailure(
          'BookingThrottledError',
          'BookingThrottledError',
        );
      await _pump(tester, repository: repository);

      await _fillForm(tester);
      await _tap(tester, 'Reservar espacio');

      expect(find.textContaining('muchas reservas en línea'), findsOneWidget);
    });

    testWidgets(
      'Success: a site key on a platform without the widget books directly',
      (tester) async {
        // Flutter tests run on the VM, where the Turnstile stub is selected.
        final repository = await _pump(tester, captchaSiteKey: 'site-key');

        expect(find.text('Verificación de seguridad'), findsNothing);
        await _fillForm(tester);
        await _tap(tester, 'Reservar espacio');

        expect(repository.reserveCalls, 1);
        expect(repository.lastCaptchaToken, isNull);
      },
    );
  });

  testWidgets('Success: shows the lot, availability and the form', (
    tester,
  ) async {
    await _pump(tester);

    expect(find.text('Reserva tu espacio'), findsOneWidget);
    expect(find.text('Parqueadero Central'), findsOneWidget);
    expect(find.text('Disponibilidad ahora'), findsOneWidget);
    expect(find.text('4 disponibles'), findsWidgets);
    expect(find.text('Reservar espacio'), findsOneWidget);
    expect(find.text(r'Desde $5.000/hora'), findsOneWidget);
  });

  testWidgets('Success: the lot cover is shown when it has one', (
    tester,
  ) async {
    final repository = FakePublicBookingRepository()
      ..availabilityToReturn = const PublicBookingAvailability(
        lotId: 1,
        lotName: 'Central',
        coverUrl: 'http://host/cover.jpg',
      );
    await _pump(tester, repository: repository);

    expect(find.byKey(const Key('booking_cover')), findsOneWidget);
  });

  testWidgets('Success: the hero offers directions to the lot', (tester) async {
    await _pump(tester);

    expect(find.text('Cómo llegar'), findsOneWidget);
  });

  testWidgets('Success: availability refreshes on its own', (tester) async {
    final repository = await _pump(
      tester,
      refreshInterval: const Duration(seconds: 30),
    );
    final calls = repository.availabilityCalls;

    await tester.pump(const Duration(seconds: 31));
    await tester.pump(Duration.zero);

    expect(repository.availabilityCalls, calls + 1);
    // The silent refresh never replaces the screen with the skeleton.
    expect(find.text('Disponibilidad ahora'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Empty: a full lot hides the form and keeps the contact', (
    tester,
  ) async {
    final repository = FakePublicBookingRepository()
      ..availabilityToReturn = const PublicBookingAvailability(
        lotId: 1,
        lotName: 'Parqueadero Central',
        phone: '3001112233',
        categories: [
          PublicCategoryAvailability(
            id: 2,
            name: 'car',
            group: 'car',
            categoryCapacity: 1,
            available: 0,
          ),
          PublicCategoryAvailability(
            id: 3,
            name: 'moto',
            group: 'moto',
            categoryCapacity: 1,
            available: 0,
          ),
        ],
      );
    await _pump(tester, repository: repository);

    expect(find.text('No hay cupo en este momento'), findsOneWidget);
    expect(find.text('Reservar espacio'), findsNothing);
    expect(find.text('Consultar reserva'), findsOneWidget);
  });

  testWidgets('Success: a full category cannot be selected', (tester) async {
    final repository = FakePublicBookingRepository()
      ..availabilityToReturn = sampleAvailability(full: true);
    await _pump(tester, repository: repository);

    expect(find.text('Completo'), findsWidgets);
    await tester.tap(find.text('Car'));
    await tester.pumpAndSettle();

    // No selected card and the submit still asks for a category.
    await tester.enterText(find.byType(TextField).at(0), 'ABC123');
    await tester.enterText(find.byType(TextField).at(1), '3001112233');
    await tester.enterText(find.byType(TextField).at(2), 'Ana');
    await tester.tap(find.text('Reservar espacio'));
    await tester.pumpAndSettle();

    expect(find.text('Elige un tipo de vehículo'), findsOneWidget);
  });

  testWidgets('Success: selecting a category books the space', (tester) async {
    final repository = await _pump(tester);

    await tester.tap(find.text('Car'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'abc123');
    await tester.enterText(find.byType(TextField).at(1), '3001112233');
    await tester.enterText(find.byType(TextField).at(2), 'Ana');
    await tester.tap(find.text('Reservar espacio'));
    await tester.pumpAndSettle();

    expect(repository.lastPlate, 'ABC123');
    expect(repository.lastCategoryId, 2);
    expect(repository.lastPhone, '3001112233');
    expect(repository.lastName, 'Ana');
    expect(find.text('¡Reserva confirmada!'), findsOneWidget);
    expect(find.text('#12'), findsOneWidget);
  });

  testWidgets('Success: the customer cancels the hold from the confirmation', (
    tester,
  ) async {
    final repository = await _pump(tester);

    await tester.tap(find.text('Car'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'ABC123');
    await tester.enterText(find.byType(TextField).at(1), '3001112233');
    await tester.enterText(find.byType(TextField).at(2), 'Ana');
    await tester.tap(find.text('Reservar espacio'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancelar reserva'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cancelar tu reserva?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Cancelar reserva'));
    await tester.pumpAndSettle();

    expect(repository.cancelCalls, 1);
    expect(repository.lastCancelId, 12);
    expect(repository.lastCancelPhone, '3001112233');
    expect(find.text('Reserva cancelada'), findsOneWidget);
  });

  testWidgets('Failure: a rejected cancellation explains itself', (
    tester,
  ) async {
    final repository = FakePublicBookingRepository()
      ..availabilityToReturn = sampleAvailability()
      ..cancelError = const ValidationFailure(
        'ReservationNotFoundError',
        'ReservationNotFoundError',
      );
    await _pump(tester, repository: repository);

    await tester.tap(find.text('Car'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'ABC123');
    await tester.enterText(find.byType(TextField).at(1), '3001112233');
    await tester.enterText(find.byType(TextField).at(2), 'Ana');
    await tester.tap(find.text('Reservar espacio'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Cancelar reserva'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cancelar reserva'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No encontramos esa reserva. Revisa el código o llama al parqueadero.',
      ),
      findsOneWidget,
    );
    expect(find.text('¡Reserva confirmada!'), findsOneWidget);
  });

  testWidgets('Success: a returning customer finds and cancels the hold', (
    tester,
  ) async {
    final repository = FakePublicBookingRepository()
      ..availabilityToReturn = sampleAvailability()
      ..lookupToReturn = PublicReservation(
        id: 42,
        plate: 'ABC123',
        categoryName: 'car',
        reservedUntil: DateTime(2026, 11, 10, 20),
      );
    await _pump(tester, repository: repository);

    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('booking_lookup_code')), '42');
    await tester.enterText(
      find.byKey(const Key('booking_lookup_phone')),
      '3001112233',
    );
    await tester.tap(find.text('Consultar reserva'));
    await tester.pumpAndSettle();

    expect(repository.lastLookupId, 42);
    expect(repository.lastLookupPhone, '3001112233');
    expect(find.text('Reserva de ABC123'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancelar reserva'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar reserva'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Cancelar reserva'));
    await tester.pumpAndSettle();

    expect(repository.cancelCalls, 1);
    expect(repository.lastCancelId, 42);
    expect(repository.lastCancelPlate, 'ABC123');
    expect(find.text('Reserva cancelada'), findsOneWidget);
  });

  testWidgets('Failure: the lookup explains when nothing matches', (
    tester,
  ) async {
    await _pump(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('booking_lookup_code')), '99');
    await tester.enterText(
      find.byKey(const Key('booking_lookup_phone')),
      '3001112233',
    );
    await tester.tap(find.text('Consultar reserva'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'No encontramos una reserva activa con esos datos. '
        'Revisa el código y el celular.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Failure: the lookup asks for a valid code and mobile', (
    tester,
  ) async {
    await _pump(tester);

    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('booking_lookup_code')), '4');
    await tester.enterText(
      find.byKey(const Key('booking_lookup_phone')),
      '6011234567',
    );
    await tester.tap(find.text('Consultar reserva'));
    await tester.pumpAndSettle();

    expect(find.text('Escribe el código y un celular válido.'), findsOneWidget);
  });

  testWidgets('Failure: the form validates plate and phone', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Reservar espacio'));
    await tester.pumpAndSettle();

    expect(find.text('Ingresa una placa válida.'), findsOneWidget);
    expect(
      find.text('Ingresa un celular válido de 10 dígitos (empieza por 3).'),
      findsOneWidget,
    );
    expect(find.text('Ingresa tu nombre.'), findsOneWidget);
  });

  testWidgets('Failure: a rejected reservation shows the reason', (
    tester,
  ) async {
    final repository = FakePublicBookingRepository()
      ..availabilityToReturn = sampleAvailability()
      ..reserveError = const ValidationFailure(
        'CategoryFullError',
        'CategoryFullError',
      );
    await _pump(tester, repository: repository);

    await tester.tap(find.text('Car'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'ABC123');
    await tester.enterText(find.byType(TextField).at(1), '3001112233');
    await tester.enterText(find.byType(TextField).at(2), 'Ana');
    await tester.tap(find.text('Reservar espacio'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Ese tipo de vehículo ya no tiene espacio. Elige otro o intenta más tarde.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Empty: a lot without categories explains itself', (
    tester,
  ) async {
    final repository = FakePublicBookingRepository()
      ..availabilityToReturn = const PublicBookingAvailability(
        lotId: 1,
        lotName: 'Central',
      );
    await _pump(tester, repository: repository);

    expect(
      find.text('No hay tipos de vehículo configurados. Llama al parqueadero.'),
      findsOneWidget,
    );
  });

  testWidgets('Failure: a load error offers a retry', (tester) async {
    final repository = FakePublicBookingRepository()
      ..availabilityError = const NetworkFailure('offline');
    await _pump(tester, repository: repository);

    expect(find.text('Reintentar'), findsOneWidget);
    repository
      ..availabilityError = null
      ..availabilityToReturn = sampleAvailability();
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.text('Disponibilidad ahora'), findsOneWidget);
  });

  testWidgets('A11y: the public page fits a phone', (tester) async {
    await _pump(tester, size: const Size(400, 2200));

    expect(tester.takeException(), isNull);
    expect(find.text('Reserva tu espacio'), findsOneWidget);
  });

  testWidgets('Failure: submitting without a type explains it in the form', (
    tester,
  ) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField).at(0), 'ABC123');
    await tester.enterText(find.byType(TextField).at(1), '3001112233');
    await tester.enterText(find.byType(TextField).at(2), 'Ana');
    await _tap(tester, 'Reservar espacio');

    expect(find.text('Elige un tipo de vehículo'), findsOneWidget);
    expect(find.textContaining('Tipo elegido'), findsNothing);

    await tester.tap(find.text('Car'));
    await tester.pumpAndSettle();

    expect(find.text('Elige un tipo de vehículo'), findsNothing);
    expect(find.text('Tipo elegido: Car'), findsOneWidget);
  });

  testWidgets('Success: the form says why the phone is asked', (tester) async {
    await _pump(tester);

    expect(
      find.text('Lo usamos para que puedas consultar o cancelar tu reserva.'),
      findsOneWidget,
    );
  });

  testWidgets('Success: the confirmation code can be copied', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _pump(tester);
    await _fillForm(tester);
    await _tap(tester, 'Reservar espacio');

    expect(find.textContaining('Guarda este código'), findsOneWidget);
    await tester.tap(find.byKey(const Key('booking_copy_code')));
    await tester.pumpAndSettle();

    expect(copied, ['12']);
    expect(find.text('Código copiado'), findsOneWidget);
  });

  testWidgets('Success: the form estimates the price as choices change', (
    tester,
  ) async {
    final repo = await _pump(tester, size: const Size(800, 2400));
    expect(find.byKey(const Key('booking_estimate')), findsNothing);

    await tester.tap(find.byType(BookingCategoryCard).first);
    await tester.pumpAndSettle();
    expect(find.text(r'Estimado por 2 h: $10.000'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '4 h'));
    await tester.pumpAndSettle();
    expect(find.text(r'Estimado por 4 h: $20.000'), findsOneWidget);
    expect(repo.estimateRequests, hasLength(2));

    // Reloading drops the price; it comes back for the same choice.
    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pumpAndSettle();
    expect(find.text(r'Estimado por 4 h: $20.000'), findsOneWidget);
  });

  testWidgets('Failure: without an estimate the booking still works', (
    tester,
  ) async {
    final repo = FakePublicBookingRepository()
      ..availabilityToReturn = sampleAvailability()
      ..estimateError = const NetworkFailure('offline');
    await _pump(tester, repository: repo, size: const Size(800, 2400));

    await tester.tap(find.byType(BookingCategoryCard).first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('booking_estimate')), findsNothing);
    final submit = tester.widget<FilledButton>(
      find.ancestor(
        of: find.byIcon(Icons.event_available),
        matching: find.bySubtype<FilledButton>(),
      ),
    );
    expect(submit.onPressed, isNotNull);
  });

  testWidgets('Security: a customer is never told about a session', (
    tester,
  ) async {
    await _pump(
      tester,
      repository: FakePublicBookingRepository()
        ..availabilityError = const AuthenticationFailure(
          'Invalid credentials',
          'InvalidTokenError',
        ),
    );

    expect(find.text(_unavailable), findsOneWidget);
    expect(find.textContaining('sesión'), findsNothing);
    expect(find.textContaining('PIN incorrecto'), findsNothing);
  });
}
