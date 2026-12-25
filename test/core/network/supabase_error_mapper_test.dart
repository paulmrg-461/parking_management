import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/network/supabase_error_mapper.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

void main() {
  test('Success: SQL domain messages keep their code for localization', () {
    final failure = mapSupabaseError(
      const PostgrestException(
        message: 'DuplicateOpenSessionError',
        code: 'P0001',
      ),
    );

    expect(
      failure,
      const ValidationFailure(
        'DuplicateOpenSessionError',
        'DuplicateOpenSessionError',
      ),
    );
  });

  test('Failure: constraint violations are invalid data', () {
    final failure = mapSupabaseError(
      const PostgrestException(message: 'check failed', code: '23514'),
    );

    expect(failure, isA<ValidationFailure>());
    expect(failure.code, 'InvalidDataError');
  });

  test('Security: anon/RLS denials are forbidden, not auth failures', () {
    final failure = mapSupabaseError(
      const PostgrestException(message: 'denied', code: '42501'),
    );

    expect(failure, isA<ValidationFailure>());
    expect(failure.code, 'PermissionDeniedError');
  });

  test('Security: Edge Function admin checks map to a forbidden code', () {
    final failure = mapSupabaseError(
      const FunctionException(
        status: 403,
        details: {'message': 'AdminRequiredError'},
      ),
    );

    expect(
      failure,
      const ValidationFailure('AdminRequiredError', 'AdminRequiredError'),
    );
  });

  test('Security: a function 401 for an expired session keeps its code', () {
    final failure = mapSupabaseError(
      const FunctionException(
        status: 401,
        details: {'message': 'InvalidTokenError'},
      ),
    );

    expect(
      failure,
      const AuthenticationFailure('InvalidTokenError', 'InvalidTokenError'),
    );
  });

  test('Security: any other function 401 stays without a code', () {
    for (final details in <Object>[
      {'message': 'AuthenticationError'},
      {'message': 'Invalid JWT'},
      'Unauthorized',
    ]) {
      final failure = mapSupabaseError(
        FunctionException(status: 401, details: details),
      );

      expect(failure, isA<AuthenticationFailure>(), reason: '$details');
      expect(failure.code, isNull, reason: '$details');
    }
  });

  test('Security: a token the functions router rejects is expired', () {
    for (final code in [
      'UNAUTHORIZED_LEGACY_JWT',
      'UNAUTHORIZED_ASYMMETRIC_JWT',
      'UNAUTHORIZED_INVALID_JWT_FORMAT',
    ]) {
      final failure = mapSupabaseError(
        FunctionException(
          status: 401,
          details: {'code': code, 'message': 'Invalid JWT', 'msg': 'x'},
        ),
      );

      expect(failure, isA<AuthenticationFailure>(), reason: code);
      expect(failure.code, 'InvalidTokenError', reason: code);
    }
  });

  test('Failure: a router error that is not a 401 is not a session', () {
    final failure = mapSupabaseError(
      const FunctionException(
        status: 503,
        details: {'code': 'BOOT_ERROR', 'message': 'Function failed'},
      ),
    );

    expect(failure, isA<ServerFailure>());
  });

  test('Failure: network errors are offline failures', () {
    expect(mapSupabaseError(ClientException('down')), isA<NetworkFailure>());
    expect(mapSupabaseError(TimeoutException('slow')), isA<NetworkFailure>());
  });

  test('Security: capacity errors keep the code for the localized message', () {
    for (final code in [
      'CategoryFullError',
      'ParkingFullError',
      'KeysFullError',
    ]) {
      final failure = mapSupabaseError(
        PostgrestException(message: code, code: 'P0001'),
      );
      expect(failure, isA<ValidationFailure>());
      expect(failure.code, code);
    }
  });

  group('transient and session errors', () {
    tearDown(() => hasAuthSession = () => true);

    test('Failure: gateway 5xx without a JSON body is a server failure', () {
      for (final code in ['500', '502', '503', '504']) {
        final failure = mapSupabaseError(
          PostgrestException(message: 'Bad gateway', code: code),
        );
        expect(failure, isA<ServerFailure>(), reason: code);
      }
    });

    test('Failure: serialization, deadlock, timeout and pool errors retry', () {
      for (final code in ['40001', '40P01', '57014', '53300']) {
        final failure = mapSupabaseError(
          PostgrestException(message: 'busy', code: code),
        );
        expect(failure, isA<ServerFailure>(), reason: code);
      }
    });

    test(
      'Security: PGRST301/303 (bad or expired JWT) is an expired session',
      () {
        for (final code in ['PGRST301', 'PGRST303']) {
          final failure = mapSupabaseError(
            PostgrestException(message: 'JWT expired', code: code),
          );

          expect(failure, isA<AuthenticationFailure>(), reason: code);
          expect(failure.code, 'InvalidTokenError', reason: code);
        }
      },
    );

    test(
      'Security: InvalidTokenError (message or hint) is an auth failure',
      () {
        final byMessage = mapSupabaseError(
          const PostgrestException(message: 'InvalidTokenError', code: 'P0001'),
        );
        final byHint = mapSupabaseError(
          const PostgrestException(
            message: 'raised',
            code: 'P0001',
            hint: 'InvalidTokenError',
          ),
        );

        expect(byMessage, isA<AuthenticationFailure>());
        expect(byMessage.code, 'InvalidTokenError');
        expect(byHint, isA<AuthenticationFailure>());
      },
    );

    test('Security: 42501 without a session is an auth failure', () {
      hasAuthSession = () => false;

      final failure = mapSupabaseError(
        const PostgrestException(message: 'denied', code: '42501'),
      );

      expect(failure, isA<AuthenticationFailure>());
    });
  });

  test('Security: integrity codes are non-retryable validation failures', () {
    for (final code in [
      'LostTicketPassMethodError',
      'StaleExitTimeError',
      'EvidenceNotFoundError',
      'EvidenceAlreadyUsedError',
    ]) {
      final viaRpc = mapSupabaseError(
        PostgrestException(message: code, code: 'P0001'),
      );
      final viaFunction = mapSupabaseError(
        FunctionException(status: 409, details: {'message': code}),
      );
      expect(viaRpc, ValidationFailure(code, code), reason: code);
      expect(viaFunction.code, code, reason: code);
    }
  });

  test('Failure: the refusals of admin-users keep their code', () {
    for (final code in ['LastAdminError', 'CannotDeleteSelfError']) {
      expect(
        mapSupabaseError(
          FunctionException(status: 409, details: {'message': code}),
        ),
        ValidationFailure(code, code),
      );
    }
  });

  test('Success: an already typed failure keeps its identity', () {
    const conflict = VersionConflictFailure({'id': 1, 'version': 3});

    expect(mapSupabaseError(conflict), same(conflict));
  });

  test('Security: platform-only checks keep their specific code', () {
    final failure = mapSupabaseError(
      const PostgrestException(
        message: 'PlatformAdminRequiredError',
        code: 'P0001',
      ),
    );

    expect(
      failure,
      const ValidationFailure(
        'PlatformAdminRequiredError',
        'PlatformAdminRequiredError',
      ),
    );
  });

  test(
    'Security: a key reused with another payload is final, not transient',
    () {
      const code = 'IdempotencyKeyReusedError';

      expect(
        mapSupabaseError(
          const PostgrestException(message: code, code: 'P0001'),
        ),
        const ValidationFailure(code, code),
      );
      expect(
        mapSupabaseError(
          const FunctionException(status: 409, details: {'message': code}),
        ),
        const ValidationFailure(code, code),
      );
    },
  );

  PostgrestException refusedWithdrawal(Object? details) => PostgrestException(
    message: 'InvalidCashMovementAmount',
    code: 'P0001',
    hint: 'WithdrawalExceedsCashError',
    details: details,
  );

  test('Success: a withdrawal over the cash carries what is available', () {
    expect(
      mapSupabaseError(refusedWithdrawal('10000')),
      const WithdrawalExceedsCashFailure(10000),
    );
  });

  test('Failure: without a readable amount it keeps the generic error', () {
    for (final details in [null, '', 'x']) {
      expect(
        mapSupabaseError(refusedWithdrawal(details)),
        const ValidationFailure(
          'InvalidCashMovementAmount',
          'InvalidCashMovementAmount',
        ),
      );
    }
  });

  test('Security: an exit only an admin may close is told apart', () {
    Failure refused(String? hint) => mapSupabaseError(
      PostgrestException(
        message: 'AdminRequiredError',
        code: 'P0001',
        hint: hint,
      ),
    );

    // The message is what the outbox stores with a parked entry.
    expect(
      refused('ExitMethodAdminError'),
      const ValidationFailure('ExitMethodAdminError', 'ExitMethodAdminError'),
    );
    expect(refused(null).code, 'AdminRequiredError');
    expect(refused('Something else').code, 'AdminRequiredError');
  });

  test('Failure: a plate that already holds a place is told apart', () {
    Failure refused(String? hint) => mapSupabaseError(
      PostgrestException(
        message: 'ReservationLimitError',
        code: 'P0001',
        hint: hint,
      ),
    );

    expect(refused('ReservationExistsError').code, 'ReservationExistsError');
    expect(refused(null).code, 'ReservationLimitError');
  });

  // A database that restarts or fails over: PostgREST is up and answers these.
  for (final code in [
    'PGRST000',
    'PGRST001',
    'PGRST002',
    'PGRST003',
    '57P01',
    '57P02',
    '57P03',
    '08000',
    '08006',
    '53000',
    '53100',
    '53200',
    '55P03',
    '25006',
  ]) {
    test('Failure: $code means try again later, the write stays queued', () {
      final failure = mapSupabaseError(
        PostgrestException(message: 'no connection', code: code),
      );

      expect(failure, isA<ServerFailure>());
    });
  }
}
