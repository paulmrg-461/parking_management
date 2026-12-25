import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/l10n/failure_messages.dart';
import 'package:parking_management/core/l10n/l10n.dart';

void main() {
  late AppLocalizations es;

  setUpAll(() async {
    es = await AppLocalizations.delegate.load(const Locale('es'));
  });

  test('Success: a known backend code is localized to Spanish', () {
    const failure = ValidationFailure(
      'Session already closed',
      'SessionAlreadyClosedError',
    );
    expect(es.failure(failure), 'Esta salida ya fue registrada');
  });

  test('Success: client codes are localized too', () {
    const failure = ValidationFailure('x', ClientFailureCodes.emptyPlate);
    expect(es.failure(failure), 'Ingresa la placa');
  });

  test('Failure: the last admin of a lot says how to go on', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    const failure = ValidationFailure('LastAdminError', 'LastAdminError');
    expect(
      es.failure(failure),
      'Es el último administrador activo de una sede o del sistema. '
      'Primero asigna otro administrador a esa sede y repite el cambio.',
    );
    expect(
      en.failure(failure),
      'This is the last active administrator of a site or of the system. '
      'First give that site another administrator, then repeat the change.',
    );
  });

  test('Success: a plate outside the lot says how to bring it in', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    const failure = ValidationFailure('x', ClientFailureCodes.vehicleNotInLot);
    expect(
      es.failure(failure),
      'Esa placa ya está registrada, pero no en este parqueadero. '
      'Aparecerá aquí con su primer ingreso o reserva.',
    );
    expect(
      en.failure(failure),
      'That plate is already registered, but not in this lot. '
      'It will show here after its first check-in or reservation.',
    );
  });

  test(
    'Success: the conflict codes are localized in Spanish and English',
    () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));

      expect(
        es.failure(const VersionConflictFailure(null)),
        'Otra persona cambió este registro. Revisa el conflicto desde el ícono de sincronización.',
      );
      expect(
        es.failure(
          const ValidationFailure('x', ClientFailureCodes.conflictPending),
        ),
        'Resuelve primero el conflicto pendiente de este registro.',
      );
      expect(
        es.failure(const ValidationFailure('x', 'VersionRequiredError')),
        'Actualiza la aplicación para editar este registro.',
      );
      expect(
        es.failure(const ValidationFailure('x', 'MinVersionRequiredError')),
        'Define primero la versión mínima de la app.',
      );
      expect(
        en.failure(const VersionConflictFailure(null)),
        'Someone else changed this record. Review the conflict from the sync icon.',
      );
    },
  );

  test(
    'Success: every loyalty code has a localized text in es and en',
    () async {
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      const codes = [
        'LoyaltyDisabledError',
        'InvalidLoyaltySettingsError',
        'InvalidLoyaltyChoiceError',
        'NoRewardAvailableError',
        'LoyaltyReasonRequiredError',
        'LoyaltyAdjustRangeError',
        'LoyaltyAccountNotFoundError',
      ];
      for (final code in codes) {
        final failure = ValidationFailure(code, code);
        expect(es.failure(failure), isNot(code), reason: code);
        expect(en.failure(failure), isNot(code), reason: code);
      }
      expect(
        codes.map((code) => es.failure(ValidationFailure(code, code))).toSet(),
        hasLength(codes.length),
      );
    },
  );

  test('Success: every AI code is localized in es and en', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    const codes = [
      'AiBudgetExceededError',
      'AiUnavailableError',
      'AiBusyError',
      'AiTimeoutError',
      'AiUpstreamError',
      'AiRefusedError',
      'AiAnswerInvalidError',
      'AiIterationLimitError',
      'AiTokenLimitError',
      'AiQuestionInvalidError',
    ];
    for (final code in codes) {
      final failure = ValidationFailure(code, code);
      expect(es.failure(failure), isNot(code), reason: code);
      expect(en.failure(failure), isNot(code), reason: code);
    }
  });

  test('Success: a key reused with other data has its own text', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    const reused = ValidationFailure('x', 'IdempotencyKeyReusedError');

    expect(es.failure(reused), es.errorIdempotencyReused);
    expect(en.failure(reused), en.errorIdempotencyReused);
    expect(es.failure(reused), isNot(es.errorIdempotency));
  });

  test('Failure: unknown code falls back to the backend detail', () {
    const failure = ValidationFailure('PIN must be 4 to 6 digits', 'Weird');
    expect(es.failure(failure), 'PIN must be 4 to 6 digits');
  });

  test('Failure: network/server failures get generic Spanish texts', () {
    expect(es.failure(const NetworkFailure('x')), es.errorNetwork);
    expect(es.failure(const ServerFailure('x')), es.errorServer);
  });

  test('Security: auth failures never echo raw server text', () {
    expect(
      es.failure(const AuthenticationFailure('Invalid credentials')),
      'Usuario o PIN incorrectos',
    );
    expect(
      es.failure(const AuthenticationFailure('Forbidden')),
      es.errorForbidden,
    );
  });

  group('pages without a login', () {
    test('Security: a rejected token never talks about a session or PIN', () {
      for (final failure in const <Failure>[
        AuthenticationFailure('Invalid credentials', 'InvalidTokenError'),
        AuthenticationFailure('Invalid credentials'),
        ValidationFailure('InvalidTokenError', 'InvalidTokenError'),
      ]) {
        expect(es.publicFailure(failure), es.errorServer);
        expect(es.publicErrorText('raw', failure), es.errorServer);
      }
    });

    test('Success: any other failure keeps its text', () {
      const full = ValidationFailure('x', 'ParkingFullError');

      expect(es.publicFailure(full), es.errorParkingFull);
      expect(es.publicFailure(const NetworkFailure()), es.errorNetwork);
      expect(es.publicErrorText('legacy', null), 'legacy');
    });
  });

  test('Rate limited: shows the minutes to wait', () {
    const failure = RateLimitedFailure(
      'Too many',
      retryAfter: Duration(seconds: 90),
    );
    expect(
      es.failure(failure),
      'Demasiados intentos. Intenta de nuevo en 2 min',
    );
  });

  group('billing and evidence integrity codes', () {
    late AppLocalizations en;

    setUpAll(() async {
      en = await AppLocalizations.delegate.load(const Locale('en'));
    });

    const codes = [
      'LostTicketPassMethodError',
      'InvalidEntryTimeError',
      'StaleExitTimeError',
      'EvidenceNotFoundError',
      'EvidenceAlreadyUsedError',
    ];

    test('Success: each code has its own Spanish and English text', () {
      for (final code in codes) {
        final failure = ValidationFailure(code, code);
        expect(es.failure(failure), isNot(code), reason: code);
        expect(en.failure(failure), isNot(code), reason: code);
      }
      expect(
        codes.map((c) => es.failure(ValidationFailure(c, c))).toSet(),
        hasLength(codes.length),
      );
    });

    test('Failure: the raw P0001 message maps to the localized code', () {
      expect(
        es.failure(
          const ValidationFailure('StaleExitTimeError', 'StaleExitTimeError'),
        ),
        es.errorStaleExitTime,
      );
    });

    test('Security: a rejected pass method on a lost ticket is explained', () {
      expect(
        en.failure(const ValidationFailure('x', 'LostTicketPassMethodError')),
        en.errorLostTicketPassMethod,
      );
    });
  });

  test('Success: the user, lot and WhatsApp codes are localized', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    const codes = [
      'InvalidTemplateError',
      'WhatsappRateLimitError',
      'UsernameTakenError',
      'LotRequiredError',
      'InvalidRoleError',
      'LotAccessDeniedError',
      'ReservationLimitError',
    ];
    for (final code in codes) {
      final failure = ValidationFailure('raw', code);
      expect(es.failure(failure), isNot('raw'), reason: code);
      expect(en.failure(failure), isNot('raw'), reason: code);
      expect(en.failure(failure), isNot(es.failure(failure)), reason: code);
    }
    expect(
      en.failure(const ValidationFailure('x', 'LotAccessDeniedError')),
      'You do not have access to this parking lot',
    );
  });

  test('Success: the cash control refusals say what to do', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    const withdrawal = WithdrawalExceedsCashFailure(12500);
    const exit = ValidationFailure('x', 'ExitMethodAdminError');

    expect(
      es.failure(withdrawal),
      r'El retiro supera el efectivo del turno. Disponible: $12.500.',
    );
    expect(en.failure(withdrawal), contains(r'Available: $12.500.'));
    expect(es.failure(exit), startsWith('Solo un administrador puede cerrar'));
    expect(en.failure(exit), startsWith('Only an admin can close'));
  });

  test('Success: a repeated reservation says that the plate has one', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    const failure = ValidationFailure('x', 'ReservationExistsError');

    expect(es.failure(failure), 'Ya hay una reserva activa para esta placa');
    expect(en.failure(failure), contains('active reservation for this plate'));
  });
}
