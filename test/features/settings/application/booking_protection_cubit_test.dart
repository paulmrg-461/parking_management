import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/settings/application/booking_protection_cubit.dart';
import 'package:parking_management/features/settings/domain/entities/booking_protection.dart';

import '../../../helpers/fake_booking_protection_repository.dart';

const _off = BookingProtection(lotId: 1, captcha: false, hourlyLimit: 20);
const _on = BookingProtection(lotId: 1, captcha: true, hourlyLimit: 20);

void main() {
  late FakeBookingProtectionRepository repository;

  Future<BookingProtectionCubit> loaded({
    BookingProtection stored = _off,
    bool configured = true,
    CaptchaServer server = CaptchaServer.unknown,
    Completer<void>? serverGate,
  }) async {
    repository = FakeBookingProtectionRepository(stored)
      ..server = server
      ..serverGate = serverGate;
    final cubit = BookingProtectionCubit(
      repository,
      captchaConfigured: configured,
    );
    addTearDown(cubit.close);
    await cubit.load();
    await pumpEventQueue();
    return cubit;
  }

  BookingProtectionLoaded stateOf(BookingProtectionCubit cubit) =>
      cubit.state as BookingProtectionLoaded;

  test('Success: load seeds the form with the saved values', () async {
    final cubit = await loaded();

    expect(stateOf(cubit).saved, _off);
    expect(stateOf(cubit).limitInput, '20');
    expect(stateOf(cubit).dirty, isFalse);
  });

  test('Success: save stores both values and clears the dirty flag', () async {
    final cubit = await loaded();

    cubit
      ..editCaptcha(true)
      ..editLimit('50');
    expect(stateOf(cubit).enablesCaptcha, isTrue);
    await cubit.save();

    expect(repository.saves, [
      const BookingProtection(lotId: 1, captcha: true, hourlyLimit: 50),
    ]);
    expect(stateOf(cubit).submission, isA<SubmissionSucceeded<Object?>>());
    expect(stateOf(cubit).dirty, isFalse);
  });

  test('Success: a lot without a settings row is the empty state', () async {
    repository = FakeBookingProtectionRepository(null);
    final cubit = BookingProtectionCubit(repository, captchaConfigured: true);
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state, isA<BookingProtectionEmpty>());
  });

  test('Failure: a load error is retryable', () async {
    repository = FakeBookingProtectionRepository()
      ..loadError = const NetworkFailure('offline');
    final cubit = BookingProtectionCubit(repository, captchaConfigured: true);
    addTearDown(cubit.close);

    await cubit.load();
    expect(cubit.state, isA<BookingProtectionFailure>());

    repository.loadError = null;
    await cubit.load();
    expect(cubit.state, isA<BookingProtectionLoaded>());
  });

  test('Failure: a rejected save keeps the entered values', () async {
    final cubit = await loaded();
    repository.saveError = const NetworkFailure('offline');

    cubit
      ..editCaptcha(true)
      ..editLimit('75');
    await cubit.save();

    expect(stateOf(cubit).submission, isA<SubmissionFailed>());
    expect(stateOf(cubit).captcha, isTrue);
    expect(stateOf(cubit).limitInput, '75');
    expect(stateOf(cubit).saved, _off);
  });

  for (final input in ['', '0', '1001', 'abc', '-3']) {
    test('Failure: the ceiling "$input" is never sent', () async {
      final cubit = await loaded();

      cubit.editLimit(input);
      await cubit.save();

      expect(stateOf(cubit).limit, isNull);
      expect(repository.saves, isEmpty);
    });
  }

  for (final input in ['1', '1000']) {
    test('Success: the boundary "$input" is accepted', () async {
      final cubit = await loaded();

      cubit.editLimit(input);
      await cubit.save();

      expect(repository.saves.single.hourlyLimit, int.parse(input));
    });
  }

  test('Failure: a second save while one is running is ignored', () async {
    final cubit = await loaded();
    repository.saveGate = Completer<void>();
    cubit.editLimit('30');

    final first = cubit.save();
    await cubit.save();
    cubit.editLimit('99');
    repository.saveGate!.complete();
    await first;

    expect(repository.saves, hasLength(1));
    expect(stateOf(cubit).limitInput, '30');
  });

  test('Success: a refresh keeps unsaved edits of the same lot', () async {
    final cubit = await loaded();
    cubit.editLimit('30');
    repository.stored = _on;

    await cubit.load();

    expect(stateOf(cubit).saved, _on);
    expect(stateOf(cubit).limitInput, '30');
    expect(stateOf(cubit).captcha, isTrue, reason: 'untouched field follows');
  });

  test('Failure: a failed refresh gives the edits back on retry', () async {
    final cubit = await loaded();
    cubit.editLimit('30');
    repository.loadError = const NetworkFailure('offline');

    await cubit.load();
    expect(cubit.state, isA<BookingProtectionFailure>());
    expect(cubit.hasUnsavedEdits, isTrue);

    repository.loadError = null;
    await cubit.load();
    expect(stateOf(cubit).limitInput, '30');
  });

  test('Security: edits of one lot never move to another lot', () async {
    final cubit = await loaded();
    cubit.editLimit('30');
    const other = BookingProtection(lotId: 2, captcha: false, hourlyLimit: 7);
    repository.stored = other;

    await cubit.load();

    expect(stateOf(cubit).saved, other);
    expect(stateOf(cubit).limitInput, '7');
  });

  test('Security: without a site key the captcha cannot be enabled', () async {
    final cubit = await loaded(configured: false);

    cubit.editCaptcha(true);
    await cubit.save();

    expect(stateOf(cubit).captcha, isFalse);
    expect(repository.saves, isEmpty);
  });

  test('Security: without a site key the captcha can be turned off', () async {
    final cubit = await loaded(stored: _on, configured: false);

    cubit.editCaptcha(false);
    await cubit.save();

    expect(repository.saves.single.captcha, isFalse);
    cubit.editCaptcha(true);
    expect(stateOf(cubit).captcha, isFalse, reason: 'cannot be re-enabled');
  });

  test('Security: a refused save surfaces the permission failure', () async {
    final cubit = await loaded();
    repository.saveError = const ValidationFailure(
      'AdminRequiredError',
      'AdminRequiredError',
    );

    cubit.editLimit('30');
    await cubit.save();

    final submission = stateOf(cubit).submission as SubmissionFailed;
    expect(submission.failure?.code, 'AdminRequiredError');
  });

  group('captcha secret of the server', () {
    test('Success: a ready server is reported and can be required', () async {
      final cubit = await loaded(server: CaptchaServer.ready);

      cubit.editCaptcha(true);
      expect(stateOf(cubit).server, CaptchaServer.ready);
      await cubit.save();

      expect(repository.saves.single.captcha, isTrue);
      expect(stateOf(cubit).server, CaptchaServer.ready);
    });

    test('Success: the form does not wait for the answer', () async {
      final gate = Completer<void>();
      final cubit = await loaded(
        server: CaptchaServer.missing,
        serverGate: gate,
      );
      expect(stateOf(cubit).server, CaptchaServer.unknown);

      gate.complete();
      await pumpEventQueue();
      expect(stateOf(cubit).server, CaptchaServer.missing);
    });

    test('Failure: an unknown server can still be required', () async {
      final cubit = await loaded();

      cubit.editCaptcha(true);

      expect(stateOf(cubit).captcha, isTrue);
    });

    test('Security: without the secret it cannot be enabled', () async {
      final cubit = await loaded(server: CaptchaServer.missing);

      cubit.editCaptcha(true);
      await cubit.save();

      expect(stateOf(cubit).captcha, isFalse);
      expect(repository.saves, isEmpty);
    });

    test('Security: without the secret it can be turned off', () async {
      final cubit = await loaded(stored: _on, server: CaptchaServer.missing);

      cubit.editCaptcha(false);
      await cubit.save();

      expect(repository.saves.single.captcha, isFalse);
      cubit.editCaptcha(true);
      expect(stateOf(cubit).captcha, isFalse, reason: 'cannot be re-enabled');
    });

    test(
      'Security: a late "missing" undoes the switch, not the ceiling',
      () async {
        final gate = Completer<void>();
        final cubit = await loaded(
          server: CaptchaServer.missing,
          serverGate: gate,
        );
        cubit
          ..editCaptcha(true)
          ..editLimit('45');

        gate.complete();
        await pumpEventQueue();

        expect(stateOf(cubit).captcha, isFalse);
        expect(stateOf(cubit).limitInput, '45');
      },
    );

    test('Failure: an answer during a save keeps the save running', () async {
      final gate = Completer<void>();
      final cubit = await loaded(
        server: CaptchaServer.missing,
        serverGate: gate,
      );
      repository
        ..saveGate = Completer<void>()
        ..saveError = const NetworkFailure('offline');
      cubit.editCaptcha(true);
      final saving = cubit.save();
      gate.complete();
      await pumpEventQueue();
      expect(stateOf(cubit).submission, isA<SubmissionInProgress>());

      repository.saveGate!.complete();
      await saving;
      expect(stateOf(cubit).submission, isA<SubmissionFailed>());
      expect(stateOf(cubit).server, CaptchaServer.missing);
      expect(stateOf(cubit).captcha, isFalse);
    });
  });
}
