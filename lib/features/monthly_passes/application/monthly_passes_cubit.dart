import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/action_result.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/attempt_key.dart';
import '../../customer_messages/domain/repositories/customer_message_repository.dart';
import '../../invoicing/application/issue_fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_outcome.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../invoicing/domain/entities/uninvoiced_payment.dart';
import '../../invoicing/domain/repositories/invoicing_repository.dart';
import '../../vehicles/domain/entities/vehicle.dart';
import '../../vehicles/domain/repositories/vehicle_repository.dart';
import '../../tariffs/domain/entities/tariff.dart';
import '../../tariffs/domain/repositories/tariff_repository.dart';
import '../domain/commands/create_monthly_pass_command.dart';
import '../domain/commands/update_monthly_pass_command.dart';
import '../domain/entities/monthly_pass.dart';
import '../domain/entities/monthly_pass_payment.dart';
import '../domain/entities/pass_receipt.dart';
import '../domain/entities/pass_renewal_offer_summary.dart';
import '../domain/repositories/monthly_pass_repository.dart';
import '../domain/repositories/pass_receipts.dart';
import '../domain/repositories/stored_pass_payments.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class MonthlyPassesState extends Equatable {
  const MonthlyPassesState();

  @override
  List<Object?> get props => const [];
}

final class MonthlyPassesInitial extends MonthlyPassesState {
  const MonthlyPassesInitial();
}

final class MonthlyPassesLoading extends MonthlyPassesState {
  const MonthlyPassesLoading();
}

/// What the last successful action did, so the page can confirm it.
enum MonthlyPassAction {
  created,
  deleted,
  payment,

  /// Nothing new: an earlier attempt from this device had collected it, and
  /// the submission carries that payment.
  paymentAlreadyStored,
  renewed,
  renewalLinkSent,
}

/// Passes plus the vehicles for the create form and a precomputed
/// vehicleId → plate map (O(1) per row).
final class MonthlyPassesLoaded extends MonthlyPassesState {
  const MonthlyPassesLoaded({
    required this.monthlyPasses,
    this.vehicles = const [],
    this.plates = const {},
    this.pendingPayments = const [],
    this.uninvoiced = const [],
    this.tariffs = const [],
    this.offers = const {},
    this.submission = const SubmissionIdle(),
    this.lastAction,
  });

  final List<MonthlyPass> monthlyPasses;
  final List<Vehicle> vehicles;
  final Map<int, String> plates;
  final Submission submission;
  final MonthlyPassAction? lastAction;
  final List<MonthlyPassPayment> pendingPayments;

  /// Paid charges that can still be invoiced (online only).
  final List<UninvoicedPassPayment> uninvoiced;

  /// Price catalog; the pass dialog prefills the monthly amount from here.
  final List<Tariff> tariffs;

  /// Renewal offers of the active lot keyed by pass id (online only).
  final Map<int, PassRenewalOfferSummary> offers;

  /// Active monthly tariffs keyed by category, for the pass dialog.
  Map<int, int> get monthlyTariffByCategory => {
    for (final tariff in tariffs)
      if (tariff.active && tariff.type == TariffType.monthly)
        tariff.categoryId: tariff.amount,
  };

  /// Monthly tariff for [categoryId], when configured and active.
  int? monthlyTariffFor(int categoryId) {
    for (final tariff in tariffs) {
      if (tariff.active &&
          tariff.type == TariffType.monthly &&
          tariff.categoryId == categoryId) {
        return tariff.amount;
      }
    }
    return null;
  }

  String plateOf(MonthlyPass pass) =>
      plates[pass.vehicleId] ?? 'Vehicle ${pass.vehicleId}';

  /// The passes the filters of the page leave.
  List<MonthlyPass> passesMatching(String query, {required bool onlyActive}) {
    final now = DateTime.now();
    return [
      for (final pass in monthlyPasses)
        if (matchesPass(pass, query) && (!onlyActive || pass.isValidAt(now)))
          pass,
    ];
  }

  /// Whether [pass] still has to be paid.
  bool isPending(MonthlyPass pass) =>
      pendingPayments.any((payment) => payment.monthlyPassId == pass.id);

  /// True when the pass matches the registry search (plate, owner or phone).
  bool matchesPass(MonthlyPass pass, String query) =>
      _matchesText(plateOf(pass), ownerNameOf(pass), phoneOf(pass), query);

  /// Same search for a pending charge (it only carries the plate, so the
  /// owner data is resolved through the loaded vehicles).
  bool matchesPayment(MonthlyPassPayment payment, String query) =>
      matchesPlate(payment.plate, query);

  bool matchesPlate(String plate, String query) {
    String? name;
    String? phone;
    for (final vehicle in vehicles) {
      if (vehicle.plate == plate) {
        name = vehicle.ownerName;
        phone = vehicle.ownerPhone;
        break;
      }
    }
    return _matchesText(plate, name, phone, query);
  }

  static bool _matchesText(
    String plate,
    String? ownerName,
    String? ownerPhone,
    String query,
  ) {
    final term = query.trim().toLowerCase();
    if (term.isEmpty) {
      return true;
    }
    return plate.toLowerCase().contains(term) ||
        (ownerName?.toLowerCase().contains(term) ?? false) ||
        (ownerPhone?.contains(term) ?? false);
  }

  /// Owner name of the pass' vehicle, when known.
  String? ownerNameOf(MonthlyPass pass) {
    for (final vehicle in vehicles) {
      if (vehicle.id == pass.vehicleId) {
        return vehicle.ownerName;
      }
    }
    return null;
  }

  /// Customer phone of the pass' vehicle, when known.
  String? phoneOf(MonthlyPass pass) {
    for (final vehicle in vehicles) {
      if (vehicle.id == pass.vehicleId) {
        return vehicle.ownerPhone;
      }
    }
    return null;
  }

  MonthlyPassesLoaded copyWith({
    List<MonthlyPass>? monthlyPasses,
    List<Vehicle>? vehicles,
    Map<int, String>? plates,
    List<MonthlyPassPayment>? pendingPayments,
    List<UninvoicedPassPayment>? uninvoiced,
    List<Tariff>? tariffs,
    Map<int, PassRenewalOfferSummary>? offers,
    Submission? submission,
    MonthlyPassAction? lastAction,
  }) => MonthlyPassesLoaded(
    monthlyPasses: monthlyPasses ?? this.monthlyPasses,
    pendingPayments: pendingPayments ?? this.pendingPayments,
    uninvoiced: uninvoiced ?? this.uninvoiced,
    tariffs: tariffs ?? this.tariffs,
    offers: offers ?? this.offers,
    vehicles: vehicles ?? this.vehicles,
    plates: plates ?? this.plates,
    submission: submission ?? this.submission,
    lastAction: lastAction ?? this.lastAction,
  );

  @override
  List<Object?> get props => [
    monthlyPasses,
    vehicles,
    plates,
    pendingPayments,
    uninvoiced,
    tariffs,
    offers,
    submission,
    lastAction,
  ];
}

/// The list itself could not be loaded (action errors never land here).
final class MonthlyPassesFailure extends MonthlyPassesState {
  const MonthlyPassesFailure(this.message, {this.failure});

  MonthlyPassesFailure.of(Failure failure)
    : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

/// One read of the page. A null list is an optional read that failed: the
/// state it is applied to keeps what it had.
class _PassLists {
  const _PassLists({
    required this.passes,
    required this.pending,
    this.uninvoiced,
    this.vehicles,
    this.tariffs,
    this.offers,
  });

  final List<MonthlyPass> passes;
  final List<MonthlyPassPayment> pending;
  final List<UninvoicedPassPayment>? uninvoiced;
  final List<Vehicle>? vehicles;
  final List<Tariff>? tariffs;
  final List<PassRenewalOfferSummary>? offers;

  MonthlyPassesLoaded applyTo(MonthlyPassesLoaded base) => base.copyWith(
    monthlyPasses: sortMonthlyPasses(passes),
    pendingPayments: pending,
    uninvoiced: uninvoiced,
    vehicles: vehicles,
    plates: _platesOf(vehicles),
    tariffs: tariffs,
    offers: _offersByPass(offers),
  );

  static Map<int, String>? _platesOf(List<Vehicle>? vehicles) =>
      vehicles == null
      ? null
      : {
          for (final vehicle in vehicles)
            if (vehicle.id != null) vehicle.id!: vehicle.plate,
        };

  static Map<int, PassRenewalOfferSummary>? _offersByPass(
    List<PassRenewalOfferSummary>? offers,
  ) => offers == null
      ? null
      : {for (final offer in offers) offer.monthlyPassId: offer};
}

class MonthlyPassesCubit extends ResilientCubit<MonthlyPassesState>
    with SingleFlight<MonthlyPassesState> {
  MonthlyPassesCubit(
    this._repository,
    this._vehicles, {
    TariffRepository? tariffs,
    CustomerMessageRepository? customerMessages,
    InvoicingRepository? invoicing,
    IssueFiscalDocument? issueFiscalDocument,
    this._storedPayments,
    this._receipts,
  }) : _tariffs = tariffs,
       _customerMessages = customerMessages,
       _invoicing = invoicing,
       _issueFiscal = issueFiscalDocument,
       super(const MonthlyPassesInitial());

  final MonthlyPassRepository _repository;
  final VehicleRepository _vehicles;
  final TariffRepository? _tariffs;
  final CustomerMessageRepository? _customerMessages;
  final InvoicingRepository? _invoicing;
  final IssueFiscalDocument? _issueFiscal;
  final StoredPassPayments? _storedPayments;
  final PassReceipts? _receipts;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  /// Vehicle filter of the last [load]; a refresh keeps the same scope.
  int? _vehicleId;

  /// Queues the pass expiry reminder for the WhatsApp dispatcher. Offline or
  /// without the messaging port it reports unavailable and changes nothing.
  Future<ActionResult<void>> enqueueExpiryReminder({
    required String phone,
    required String plate,
    required String endDateLabel,
  }) async {
    final messages = _customerMessages;
    if (messages == null) {
      return const ActionUnavailable();
    }
    try {
      await messages.enqueueWhatsapp(
        phone: phone,
        template: 'pass_expiry',
        params: [plate, endDateLabel],
      );
      return const ActionOk<void>(null);
    } on Failure catch (failure) {
      return ActionFailed(failure);
    }
  }

  /// Fiscal config for the desk payment dialog; null when unavailable,
  /// disabled or failed (the payment keeps working without a receipt).
  Future<FiscalConfig?> paymentFiscalConfig() async {
    final invoicing = _invoicing;
    if (invoicing == null) {
      return null;
    }
    try {
      final config = await invoicing.config();
      return config.enabled ? config : null;
    } on Failure {
      return null;
    }
  }

  /// The payment is already registered: it never throws, and the outcome says
  /// what the operator has to know about the invoice.
  Future<FiscalOutcome> issuePaymentFiscal(
    int paymentId, {
    FiscalConfig? config,
    FiscalCustomer? customer,
    required bool online,
  }) async =>
      await _issueFiscal?.forPassPayment(
        paymentId,
        config: config,
        customer: customer,
        online: online,
        onUnexpected: reportUnexpected,
      ) ??
      const FiscalNotApplicable();

  /// Issues the document of an earlier payment and refreshes the lists.
  Future<FiscalOutcome> issueFiscalLater(FiscalRequest request) async {
    final outcome = await retryPaymentFiscal(request);
    unawaited(_refreshLists());
    return outcome;
  }

  /// Sends the document of a collected payment again, with the same data.
  Future<FiscalOutcome> retryPaymentFiscal(FiscalRequest request) async =>
      await _issueFiscal?.retry(request, onUnexpected: reportUnexpected) ??
      const FiscalNotApplicable();

  Future<void> load({int? vehicleId}) async {
    final token = ++_listToken;
    _vehicleId = vehicleId;
    emit(const MonthlyPassesLoading());
    try {
      final lists = await _fetchLists();
      if (token == _listToken) {
        emit(lists.applyTo(const MonthlyPassesLoaded(monthlyPasses: [])));
      }
    } on Failure catch (failure) {
      if (token == _listToken) {
        emit(MonthlyPassesFailure.of(failure));
      }
    }
  }

  Future<void> create(CreateMonthlyPassCommand command) => _submit(
    () => _repository.create(command),
    action: MonthlyPassAction.created,
  );

  Future<void> update(UpdateMonthlyPassCommand command) =>
      _submit(() => _repository.update(command));

  /// Manual renewal: continues the day after the current end (or starts today
  /// for an expired pass) for 30 days, keeping the amount.
  Future<void> renew(MonthlyPass pass) async {
    final id = pass.id;
    if (id == null) {
      return;
    }
    final period = pass.renewedPeriod();
    await _submit(
      () => _repository.update(
        UpdateMonthlyPassCommand(
          id: id,
          startDate: period.start,
          endDate: period.end,
        ),
      ),
      action: MonthlyPassAction.renewed,
    );
  }

  Future<void> delete(int id) => _submit(
    () => _repository.delete(id),
    action: MonthlyPassAction.deleted,
    apply: (loaded) => loaded.copyWith(
      monthlyPasses: [
        for (final pass in loaded.monthlyPasses)
          if (pass.id != id) pass,
      ],
    ),
  );

  /// Desk collection of a pending charge. A double tap is dropped while the
  /// first call is in flight, and a retry of the same charge + method after
  /// an error/timeout reuses its idempotency key, so a lost response never
  /// registers the money twice. Answers whether THIS call registered the
  /// money: false too for [MonthlyPassAction.paymentAlreadyStored].
  Future<bool> registerPayment(int id, String method) async {
    if (isWriting) {
      return false;
    }
    final attempt = 'payment|$id|$method';
    final key = _paymentKeys.keyFor(attempt, about: '$id');
    MonthlyPassPayment? stored;
    final committed = await _submit(
      () async {
        try {
          return _collected[id] = await _repository.registerPayment(
            id,
            method,
            idempotencyKey: key,
          );
        } on Failure catch (failure) {
          stored = await _storedPayment(id, failure);
          return _collected[id] = stored ?? (throw failure);
        }
      },
      actionOf: () => stored == null
          ? MonthlyPassAction.payment
          : MonthlyPassAction.paymentAlreadyStored,
      apply: (loaded) => loaded.copyWith(
        pendingPayments: [
          for (final payment in loaded.pendingPayments)
            if (payment.id != id) payment,
        ],
      ),
    );
    if (committed) {
      _paymentKeys.releaseAbout('$id');
    }
    return committed && stored == null;
  }

  /// "Already processed" may be this desk's own collection, whose answer was
  /// lost. Best effort: without an answer the usual message stays.
  Future<MonthlyPassPayment?> _storedPayment(int id, Failure failure) async {
    if (failure.code != 'PaymentAlreadyProcessedError') {
      return null;
    }
    try {
      return await _storedPayments
          ?.find(id, _paymentKeys.keysAbout('$id'))
          .timeout(const Duration(seconds: 5));
    } on Object {
      return null;
    }
  }

  /// Keys of the collections without a known outcome: others can be collected
  /// before one of them is retried. A payment is collected once, so a kept key
  /// can only be answered with that same collection.
  final _paymentKeys = AttemptKeys();

  /// What this page collected, for its receipts.
  final _collected = <int, MonthlyPassPayment>{};

  /// Receipt of a payment this page collected; null for any other. The payment
  /// is saved, so without an answer of the server it says what the app knows.
  Future<PassReceipt?> collectedReceipt(
    int paymentId, {
    String? registeredBy,
  }) async {
    final payment = _collected[paymentId];
    if (payment == null) {
      return null;
    }
    final result = await paymentReceipt(
      payment.monthlyPassId,
    ).timeout(const Duration(seconds: 5), onTimeout: ActionUnavailable.new);
    return switch (result) {
      ActionOk(:final value) => value,
      _ => _withHolder(
        PassReceipt.ofPayment(
          payment,
          pass: _passOf(payment),
          registeredBy: registeredBy,
        ),
      ),
    };
  }

  /// Receipt of the payment of a pass, however long ago it was.
  Future<ActionResult<PassReceipt>> paymentReceipt(int passId) async {
    final receipts = _receipts;
    if (receipts == null) {
      return const ActionUnavailable();
    }
    try {
      final receipt = await receipts.find(passId);
      return receipt == null
          ? const ActionFailed(ValidationFailure('', 'PassNotPaidError'))
          : ActionOk(_withHolder(receipt));
    } on Failure catch (failure) {
      return ActionFailed(failure);
    } catch (error, stackTrace) {
      reportUnexpected(error, stackTrace);
      return const ActionFailed(
        ValidationFailure('', ClientFailureCodes.unexpected),
      );
    }
  }

  MonthlyPass? _passOf(MonthlyPassPayment payment) => switch (state) {
    MonthlyPassesLoaded(:final monthlyPasses) =>
      monthlyPasses
          .where((pass) => pass.id == payment.monthlyPassId)
          .firstOrNull,
    _ => null,
  };

  /// The owner, only as the page already shows it to this user.
  PassReceipt _withHolder(PassReceipt receipt) => receipt.withHolder(
    switch (state) {
      MonthlyPassesLoaded(:final vehicles) =>
        vehicles
            .where((vehicle) => vehicle.plate == receipt.plate)
            .firstOrNull
            ?.ownerName,
      _ => null,
    },
  );

  /// Queues the token-keyed renewal link for [pass]. Online only: offline the
  /// submission fails with the localized `NetworkFailure` and nothing is
  /// queued in the outbox.
  Future<void> sendRenewalLink(MonthlyPass pass) {
    final id = pass.id;
    if (id == null) {
      return Future<void>.value();
    }
    return _submit(
      () => _repository.sendRenewalLink(id),
      action: MonthlyPassAction.renewalLinkSent,
    );
  }

  /// Reports the outcome as soon as the mutation is committed ([apply]
  /// reflects it on the lists); the list refresh is separate so its failure
  /// can never turn a saved change into an error (the previous lists stay on
  /// screen). Answers whether the mutation was committed.
  ///
  /// Single flight: a double tap must not run the same mutation twice (a
  /// second "renew" would extend the period again).
  Future<bool> _submit(
    Future<Object?> Function() perform, {
    MonthlyPassAction? action,
    MonthlyPassAction Function()? actionOf,
    MonthlyPassesLoaded Function(MonthlyPassesLoaded loaded)? apply,
  }) async {
    final current = state;
    if (current is! MonthlyPassesLoaded) {
      return false;
    }
    final committed = await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      final Object? result;
      try {
        result = await perform();
      } on Failure catch (failure) {
        emit(
          latestOr(current).copyWith(submission: SubmissionFailed.of(failure)),
        );
        return false;
      } catch (error, stackTrace) {
        reportUnexpected(error, stackTrace);
        emit(
          latestOr(current).copyWith(
            submission: SubmissionFailed.of(
              const ValidationFailure('', ClientFailureCodes.unexpected),
            ),
          ),
        );
        return false;
      }
      final latest = latestOr(current);
      final done = actionOf?.call() ?? action;
      emit(
        (apply?.call(latest) ?? latest).copyWith(
          submission: done == null
              ? const SubmissionIdle()
              : SubmissionSucceeded<Object?>(result),
          lastAction: done,
        ),
      );
      return true;
    });
    if (committed ?? false) {
      await _refreshLists();
    }
    return committed ?? false;
  }

  Future<void> _refreshLists() async {
    final token = ++_listToken;
    try {
      final lists = await _fetchLists();
      final latest = state;
      if (token == _listToken && latest is MonthlyPassesLoaded) {
        emit(lists.applyTo(latest));
      }
    } catch (error, stackTrace) {
      // Keep the previous lists; the next load refreshes them.
      reportUnexpected(error, stackTrace);
    }
  }

  /// Everything the page shows, in the scope of the last [load].
  Future<_PassLists> _fetchLists() async {
    final passes = _repository.list(vehicleId: _vehicleId);
    final pending = _repository.pendingPayments();
    final vehicles = _optional(_vehicles.list);
    final tariffs = _optional<Tariff>(
      () async => await _tariffs?.list() ?? const [],
    );
    final offers = _optional(_repository.renewalOffers);
    final uninvoiced = _optional<UninvoicedPassPayment>(
      () async => await _invoicing?.uninvoicedPassPayments() ?? const [],
    );
    await Future.wait<Object?>([
      passes,
      pending,
      vehicles,
      tariffs,
      offers,
      uninvoiced,
    ]);
    return _PassLists(
      passes: await passes,
      pending: await pending,
      vehicles: await vehicles,
      tariffs: await tariffs,
      offers: await offers,
      uninvoiced: await uninvoiced,
    );
  }

  /// Best effort: null when the read fails. Without vehicles the rows fall
  /// back to `Vehicle <id>`; tariffs and offers are a convenience.
  Future<List<T>?> _optional<T>(Future<List<T>> Function() read) async {
    try {
      return await read();
    } catch (error, stackTrace) {
      reportUnexpected(error, stackTrace);
      return null;
    }
  }
}
