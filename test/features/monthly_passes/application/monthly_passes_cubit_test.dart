import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/action_result.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_outcome.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_settings.dart';
import 'package:parking_management/features/monthly_passes/application/monthly_passes_cubit.dart';
import 'package:parking_management/features/monthly_passes/domain/commands/create_monthly_pass_command.dart';
import 'package:parking_management/features/monthly_passes/domain/commands/update_monthly_pass_command.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass_payment.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/pass_renewal_offer_summary.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';

import '../../../helpers/fake_customer_message_repository.dart';
import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_monthly_pass_repository.dart';
import '../../../helpers/cubit_errors.dart';
import '../../../helpers/fake_vehicle_repository.dart';

final _pass = samplePass;

void main() {
  late FakeMonthlyPassRepository repository;
  late FakeVehicleRepository vehicles;
  late MonthlyPassesCubit cubit;

  setUp(() {
    repository = FakeMonthlyPassRepository();
    vehicles = FakeVehicleRepository(const [
      Vehicle(id: 1, plate: 'ABC123', categoryId: 1),
    ]);
    cubit = MonthlyPassesCubit(repository, vehicles);
  });

  tearDown(() => cubit.close());

  MonthlyPassesLoaded loaded() => cubit.state as MonthlyPassesLoaded;

  test('Success: load precomputes vehicleId -> plate', () async {
    await cubit.load();

    expect(loaded().monthlyPasses, [_pass]);
    expect(loaded().plateOf(_pass), 'ABC123');
    expect(loaded().vehicles, hasLength(1));
  });

  test('Success: create reloads the list and reports it', () async {
    await cubit.load();

    await cubit.create(
      CreateMonthlyPassCommand(
        vehicleId: 1,
        startDate: DateTime(2026, 2),
        endDate: DateTime(2026, 2, 28),
        amount: 90000,
      ),
    );

    expect(loaded().monthlyPasses, hasLength(2));
    expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
    expect(loaded().lastAction, MonthlyPassAction.created);
  });

  test('Failure: load failure emits failure state', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.load();

    expect(cubit.state, const MonthlyPassesFailure('offline'));
  });

  test(
    'Failure: a failed create keeps the list and reports the error',
    () async {
      await cubit.load();
      repository.writeError = const ValidationFailure(
        'end_date must be after start_date',
      );

      await cubit.create(
        CreateMonthlyPassCommand(
          vehicleId: 1,
          startDate: DateTime(2026, 2, 28),
          endDate: DateTime(2026, 2),
          amount: 1,
        ),
      );

      expect(loaded().monthlyPasses, [_pass]);
      expect(
        loaded().submission,
        const SubmissionFailed('end_date must be after start_date'),
      );
    },
  );

  test('Success: collecting a pending pass payment removes it', () async {
    repository.pending = [samplePayment];
    await cubit.load();

    expect(loaded().pendingPayments, [samplePayment]);

    await cubit.registerPayment(samplePayment.id, 'cash');

    expect(repository.paid, [samplePayment.id]);
    expect(loaded().pendingPayments, isEmpty);
  });

  group('after the server saved it', () {
    late List<Object> errors;
    late MonthlyPassesCubit cubit;

    setUp(() async {
      errors = recordCubitErrors();
      cubit = MonthlyPassesCubit(repository, vehicles);
      addTearDown(cubit.close);
      repository.pending = [samplePayment];
      await cubit.load();
    });

    MonthlyPassesLoaded loaded() => cubit.state as MonthlyPassesLoaded;

    test('Failure: a broken refresh keeps a sale and a renewal', () async {
      repository.listError = StateError('corrupt cache');

      await cubit.create(
        CreateMonthlyPassCommand(
          vehicleId: 1,
          startDate: DateTime(2026, 2),
          endDate: DateTime(2026, 2, 28),
          amount: 90000,
        ),
      );
      expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
      expect(loaded().lastAction, MonthlyPassAction.created);

      await cubit.renew(_pass);
      expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
      expect(loaded().lastAction, MonthlyPassAction.renewed);
      expect(loaded().monthlyPasses, isNotEmpty);
      expect(errors, [isStateError, isStateError]);
    });

    test('Failure: a broken optional read does not hide the lists', () async {
      repository.offersError = StateError('corrupt row');

      expect(await cubit.registerPayment(samplePayment.id, 'cash'), isTrue);

      expect(loaded().pendingPayments, isEmpty);
      expect(errors, [isStateError]);
    });

    test('Failure: a broken refresh keeps a collected payment', () async {
      repository.listError = StateError('corrupt cache');

      expect(await cubit.registerPayment(samplePayment.id, 'cash'), isTrue);

      expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
      expect(loaded().pendingPayments, isEmpty);
      expect(errors, [isStateError]);
    });

    test('Failure: an unexpected write error is not left spinning', () async {
      repository.writeError = StateError('bad answer');

      expect(await cubit.registerPayment(samplePayment.id, 'cash'), isFalse);

      expect(
        (loaded().submission as SubmissionFailed).failure?.code,
        ClientFailureCodes.unexpected,
      );
      expect(errors, [isStateError]);
    });
  });

  test('Success: a retried pass payment reuses its idempotency key', () async {
    repository.pending = [samplePayment];
    await cubit.load();
    repository.writeError = const NetworkFailure('timeout');

    await cubit.registerPayment(samplePayment.id, 'cash');
    repository.writeError = null;
    await cubit.registerPayment(samplePayment.id, 'cash');

    expect(repository.paymentKeys, hasLength(2));
    expect(repository.paymentKeys.first, isNotNull);
    expect(repository.paymentKeys.last, repository.paymentKeys.first);
    expect(repository.paid, [samplePayment.id]);
  });

  test(
    'Success: collecting another payment in between keeps the key',
    () async {
      repository.pending = [samplePayment];
      await cubit.load();
      repository.writeError = const ValidationFailure('Bad gateway answer');
      await cubit.registerPayment(samplePayment.id, 'cash');
      repository.writeError = null;

      await cubit.registerPayment(99, 'cash');
      await cubit.registerPayment(samplePayment.id, 'cash');

      expect(repository.paymentKeys, hasLength(3));
      expect(repository.paymentKeys.last, repository.paymentKeys.first);
    },
  );

  test('Failure: another payment or method is a new attempt', () async {
    final second = MonthlyPassPayment(
      id: 8,
      monthlyPassId: 2,
      vehicleId: 1,
      plate: 'ABC123',
      startDate: DateTime(2026, 2, 1),
      endDate: DateTime(2026, 2, 28),
      amount: 100000,
      paymentMethod: 'cash',
      status: 'pending',
      dueDate: DateTime(2026, 2, 1),
    );
    repository.pending = [samplePayment, second];
    await cubit.load();
    repository.writeError = const NetworkFailure('timeout');

    await cubit.registerPayment(samplePayment.id, 'cash');
    await cubit.registerPayment(samplePayment.id, 'card');
    repository.writeError = null;
    await cubit.registerPayment(samplePayment.id, 'card');
    await cubit.registerPayment(second.id, 'card');

    final keys = repository.paymentKeys;
    expect(keys[1], isNot(keys[0]));
    expect(keys[2], keys[1]);
    expect(keys[3], isNot(keys[2]));
  });

  test(
    'Security: a double tap on collect registers the payment once',
    () async {
      final gate = Completer<void>();
      repository.pending = [samplePayment];
      await cubit.load();
      repository.paymentGate = gate.future;

      final first = cubit.registerPayment(samplePayment.id, 'cash');
      await pumpEventQueue();
      await cubit.registerPayment(samplePayment.id, 'cash');
      gate.complete();
      await first;

      expect(repository.paymentKeys, hasLength(1));
      expect(repository.paid, [samplePayment.id]);
    },
  );

  test('Security: unknown vehicles fall back to the id label', () async {
    vehicles.listError = const NetworkFailure('offline');

    await cubit.load();

    expect(loaded().plateOf(_pass), 'Vehicle 1');
  });

  test('Success: toggling a pass keeps the submission idle for undo', () async {
    await cubit.load();

    await cubit.update(const UpdateMonthlyPassCommand(id: 1, active: false));

    expect(loaded().submission, const SubmissionIdle());
  });

  group('committed mutation, failed refresh', () {
    test('Failure: a refresh failure after create still reports success and keeps the list', () async {
      await cubit.load();
      repository.listError = const NetworkFailure('offline');

      await cubit.create(
        CreateMonthlyPassCommand(
          vehicleId: 1,
          startDate: DateTime(2026, 2),
          endDate: DateTime(2026, 2, 28),
          amount: 90000,
        ),
      );

      expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
      expect(loaded().lastAction, MonthlyPassAction.created);
      expect(loaded().monthlyPasses, [_pass]);
    });

    test(
      'Success: success is emitted before the lists are refreshed',
      () async {
        await cubit.load();
        final states = <MonthlyPassesState>[];
        final sub = cubit.stream.listen(states.add);

        await cubit.delete(1);
        await sub.cancel();

        final loadedStates = states.whereType<MonthlyPassesLoaded>().toList();
        final firstSuccess = loadedStates.indexWhere(
          (s) => s.submission is SubmissionSucceeded,
        );
        expect(firstSuccess, greaterThan(0));
        expect(
          loadedStates.last.submission,
          isA<SubmissionSucceeded<Object?>>(),
        );
      },
    );

    test(
      'Security: a rejected mutation is a failure, never a success',
      () async {
        await cubit.load();
        repository.writeError = const ValidationFailure('Forbidden');

        await cubit.delete(1);

        expect(loaded().submission, isA<SubmissionFailed>());
      },
    );
  });

  test('Success: passes and pending payments load in parallel', () async {
    final gate = Completer<void>();
    repository.listGate = gate.future;

    final pending = cubit.load();
    await pumpEventQueue();

    expect(repository.pendingCalls, 1);
    gate.complete();
    await pending;
    expect(loaded().monthlyPasses, isNotEmpty);
  });

  test('Success: load includes the renewal offers', () async {
    repository.offers = const [
      PassRenewalOfferSummary(monthlyPassId: 1, status: 'open'),
    ];
    await cubit.load();

    expect(loaded().offers[1]?.status, 'open');
    expect(repository.offersCalls, greaterThanOrEqualTo(1));
  });

  test('Failure: a failed offers read never fails the page', () async {
    repository.offersError = const NetworkFailure('offline');
    await cubit.load();

    expect(loaded().monthlyPasses, isNotEmpty);
    expect(loaded().offers, isEmpty);
  });

  test(
    'Success: sendRenewalLink reports it and refreshes the offers',
    () async {
      await cubit.load();
      repository.offers = const [
        PassRenewalOfferSummary(monthlyPassId: 1, status: 'open'),
      ];

      await cubit.sendRenewalLink(_pass);

      expect(repository.renewalLinks, [1]);
      expect(loaded().lastAction, MonthlyPassAction.renewalLinkSent);
      expect(loaded().offers[1]?.status, 'open');
    },
  );

  group('refresh after a write', () {
    MonthlyPass passOf(int id, {int vehicleId = 1, required int endsIn}) {
      final now = DateTime.now();
      return MonthlyPass(
        id: id,
        vehicleId: vehicleId,
        startDate: DateTime(now.year, now.month, now.day - 90),
        endDate: DateTime(now.year, now.month, now.day + endsIn),
        amount: 1000,
      );
    }

    List<int?> ids() => [for (final pass in loaded().monthlyPasses) pass.id];

    Future<void> write() =>
        cubit.update(const UpdateMonthlyPassCommand(id: 1, amount: 2000));

    test('Success: keeps the order of the first load', () async {
      repository.passes = [
        passOf(1, endsIn: -10),
        passOf(2, endsIn: 20),
        passOf(3, endsIn: 5),
      ];
      await cubit.load();
      expect(ids(), [3, 2, 1]);

      await write();

      expect(ids(), [3, 2, 1]);
    });

    test('Security: keeps the vehicle filter of the last load', () async {
      repository.passes = [
        passOf(1, endsIn: 20),
        passOf(2, vehicleId: 2, endsIn: 5),
      ];
      await cubit.load(vehicleId: 1);
      expect(ids(), [1]);

      await write();
      expect(ids(), [1]);

      await cubit.load();
      await write();
      expect(ids(), [2, 1]);
    });

    test('Success: brings the plates of passes added elsewhere', () async {
      await cubit.load();
      final added = passOf(9, vehicleId: 9, endsIn: 5);
      repository.passes = [added];
      vehicles.vehicles = const [
        Vehicle(id: 9, plate: 'NEW999', categoryId: 1),
      ];

      await write();

      expect(loaded().plateOf(added), 'NEW999');
    });

    test('Failure: failed optional reads keep what is on screen', () async {
      repository.offers = const [
        PassRenewalOfferSummary(monthlyPassId: 1, status: 'pending'),
      ];
      await cubit.load();
      final before = loaded();
      repository
        ..offersError = const ServerFailure('boom')
        ..passes = [passOf(2, endsIn: 5)];
      vehicles.listError = const NetworkFailure('offline');

      await write();

      expect(ids(), [2]);
      expect(loaded().plates, before.plates);
      expect(loaded().vehicles, before.vehicles);
      expect(loaded().offers, before.offers);
    });
  });

  test('Failure: a refused renewal link keeps the list', () async {
    await cubit.load();
    repository.linkError = const ValidationFailure(
      'MissingOwnerPhoneError',
      'MissingOwnerPhoneError',
    );

    await cubit.sendRenewalLink(_pass);

    expect(loaded().submission, isA<SubmissionFailed>());
    expect(loaded().monthlyPasses, isNotEmpty);
    expect(loaded().lastAction, isNot(MonthlyPassAction.renewalLinkSent));
  });

  test('Security: a double tap on create creates one pass', () async {
    final gate = Completer<void>();
    repository.writeGate = gate.future;
    await cubit.load();

    final first = cubit.create(
      CreateMonthlyPassCommand(
        vehicleId: 1,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
        amount: 50000,
      ),
    );
    await pumpEventQueue();
    await cubit.create(
      CreateMonthlyPassCommand(
        vehicleId: 1,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 31),
        amount: 50000,
      ),
    );
    gate.complete();
    await first;

    expect(repository.createCalls, 1);
  });

  test('Security: a double tap on update writes once', () async {
    final gate = Completer<void>();
    repository.writeGate = gate.future;
    await cubit.load();

    final first = cubit.update(
      UpdateMonthlyPassCommand(id: _pass.id!, endDate: DateTime(2027, 1, 31)),
    );
    await pumpEventQueue();
    await cubit.update(
      UpdateMonthlyPassCommand(id: _pass.id!, endDate: DateTime(2027, 1, 31)),
    );
    gate.complete();
    await first;

    expect(repository.updateCalls, 1);
  });

  test('Security: a double tap on renew extends the period once', () async {
    final gate = Completer<void>();
    repository.writeGate = gate.future;
    await cubit.load();

    final first = cubit.renew(_pass);
    await pumpEventQueue();
    await cubit.renew(_pass);
    gate.complete();
    await first;

    expect(repository.updateCalls, 1);
  });

  test('Security: a double tap on delete deletes once', () async {
    final gate = Completer<void>();
    repository.writeGate = gate.future;
    await cubit.load();

    final first = cubit.delete(_pass.id!);
    await pumpEventQueue();
    await cubit.delete(_pass.id!);
    gate.complete();
    await first;

    expect(repository.deleteCalls, 1);
  });

  test('Success: a second mutation works after the first completes', () async {
    await cubit.load();

    await cubit.delete(_pass.id!);
    await cubit.delete(_pass.id!);

    expect(repository.deleteCalls, 2);
  });

  group('pass side actions', () {
    test('Success: queues the expiry reminder', () async {
      final messages = FakeCustomerMessageRepository();
      final passCubit = MonthlyPassesCubit(
        repository,
        vehicles,
        customerMessages: messages,
      );
      addTearDown(passCubit.close);

      final result = await passCubit.enqueueExpiryReminder(
        phone: '+57 300 111 2233',
        plate: 'ABC123',
        endDateLabel: '31/1/2026',
      );

      expect(result, isA<ActionOk<void>>());
      expect(messages.sent.single.template, 'pass_expiry');
      expect(messages.sent.single.params, ['ABC123', '31/1/2026']);
    });

    test('Failure: a rejected reminder returns the failure', () async {
      final messages = FakeCustomerMessageRepository()
        ..error = const NetworkFailure('offline');
      final passCubit = MonthlyPassesCubit(
        repository,
        vehicles,
        customerMessages: messages,
      );
      addTearDown(passCubit.close);

      final result = await passCubit.enqueueExpiryReminder(
        phone: '+57 300 111 2233',
        plate: 'ABC123',
        endDateLabel: '31/1/2026',
      );

      expect(result, isA<ActionFailed<void>>());
      expect((result as ActionFailed<void>).failure, isA<NetworkFailure>());
    });

    test('Security: no messaging port is unavailable, not a failure', () async {
      final result = await cubit.enqueueExpiryReminder(
        phone: '+57 300 111 2233',
        plate: 'ABC123',
        endDateLabel: '31/1/2026',
      );

      expect(result, isA<ActionUnavailable<void>>());
    });

    test(
      'Success: fiscal config and pass receipt use the invoicing port',
      () async {
        final invoicing = FakeInvoicingRepository();
        final passCubit = MonthlyPassesCubit(
          repository,
          vehicles,
          invoicing: invoicing,
          issueFiscalDocument: IssueFiscalDocument(invoicing),
        );
        addTearDown(passCubit.close);

        final config = await passCubit.paymentFiscalConfig();
        expect(config, isNotNull);
        final outcome = await passCubit.issuePaymentFiscal(
          7,
          config: config,
          online: true,
        );

        expect(outcome, isA<FiscalIssued>());
        expect(invoicing.issueCalls, 1);
      },
    );

    test(
      'Failure: fiscal errors leave payment working without a receipt',
      () async {
        final invoicing = FakeInvoicingRepository()
          ..loadError = const NetworkFailure('offline')
          ..writeError = const ValidationFailure('FiscalError', 'FiscalError');
        final passCubit = MonthlyPassesCubit(
          repository,
          vehicles,
          invoicing: invoicing,
          issueFiscalDocument: IssueFiscalDocument(invoicing),
        );
        addTearDown(passCubit.close);

        final config = await passCubit.paymentFiscalConfig();
        final outcome = await passCubit.issuePaymentFiscal(
          7,
          config: const FiscalConfig(mode: FiscalMode.onRequest),
          online: true,
        );

        expect(config, isNull);
        final failed = outcome as FiscalNotIssued;
        expect(failed.failure.code, 'FiscalError');
        expect(invoicing.issueCalls, 1);

        invoicing.writeError = null;
        final retried = await passCubit.retryPaymentFiscal(failed.request);
        expect(retried, isA<FiscalIssued>());
        expect(invoicing.issueCalls, 2);
      },
    );

    test('Security: offline never issues a pass receipt', () async {
      final invoicing = FakeInvoicingRepository();
      final passCubit = MonthlyPassesCubit(
        repository,
        vehicles,
        invoicing: invoicing,
        issueFiscalDocument: IssueFiscalDocument(invoicing),
      );
      addTearDown(passCubit.close);

      final outcome = await passCubit.issuePaymentFiscal(
        7,
        config: const FiscalConfig(mode: FiscalMode.onRequest),
        online: false,
      );

      expect(outcome, const FiscalNotApplicable());
      expect(invoicing.issueCalls, 0);
    });
  });
}
