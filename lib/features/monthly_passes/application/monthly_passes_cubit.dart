import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/action_result.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/client_ref.dart';
import '../../customer_messages/domain/repositories/customer_message_repository.dart';
import '../../invoicing/application/issue_fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../invoicing/domain/repositories/invoicing_repository.dart';
import '../../vehicles/domain/entities/vehicle.dart';
import '../../vehicles/domain/repositories/vehicle_repository.dart';
import '../../tariffs/domain/entities/tariff.dart';
import '../../tariffs/domain/repositories/tariff_repository.dart';
import '../domain/commands/create_monthly_pass_command.dart';
import '../domain/commands/update_monthly_pass_command.dart';
import '../domain/entities/monthly_pass.dart';
import '../domain/entities/monthly_pass_payment.dart';
import '../domain/entities/pass_renewal_offer_summary.dart';
import '../domain/repositories/monthly_pass_repository.dart';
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
enum MonthlyPassAction { created, deleted, payment, renewed, renewalLinkSent }

/// Passes plus the vehicles for the create form and a precomputed
/// vehicleId → plate map (O(1) per row).
final class MonthlyPassesLoaded extends MonthlyPassesState {
  const MonthlyPassesLoaded({
    required this.monthlyPasses,
    this.vehicles = const [],
    this.plates = const {},
    this.pendingPayments = const [],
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

  /// True when the pass matches the registry search (plate, owner or phone).
  bool matchesPass(MonthlyPass pass, String query) =>
      _matchesText(plateOf(pass), ownerNameOf(pass), phoneOf(pass), query);

  /// Same search for a pending charge (it only carries the plate, so the
  /// owner data is resolved through the loaded vehicles).
  bool matchesPayment(MonthlyPassPayment payment, String query) {
    String? name;
    String? phone;
    for (final vehicle in vehicles) {
      if (vehicle.plate == payment.plate) {
        name = vehicle.ownerName;
        phone = vehicle.ownerPhone;
        break;
      }
    }
    return _matchesText(payment.plate, name, phone, query);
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
    List<MonthlyPassPayment>? pendingPayments,
    List<Tariff>? tariffs,
    Map<int, PassRenewalOfferSummary>? offers,
    Submission? submission,
    MonthlyPassAction? lastAction,
  }) => MonthlyPassesLoaded(
    monthlyPasses: monthlyPasses ?? this.monthlyPasses,
    pendingPayments: pendingPayments ?? this.pendingPayments,
    tariffs: tariffs ?? this.tariffs,
    offers: offers ?? this.offers,
    vehicles: vehicles,
    plates: plates,
    submission: submission ?? this.submission,
    lastAction: lastAction ?? this.lastAction,
  );

  @override
  List<Object?> get props => [
    monthlyPasses,
    vehicles,
    plates,
    pendingPayments,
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

class MonthlyPassesCubit extends ResilientCubit<MonthlyPassesState>
    with SingleFlight<MonthlyPassesState> {
  MonthlyPassesCubit(
    this._repository,
    this._vehicles, {
    TariffRepository? tariffs,
    CustomerMessageRepository? customerMessages,
    InvoicingRepository? invoicing,
    IssueFiscalDocument? issueFiscalDocument,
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

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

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

  /// Best effort: the payment is already registered; fiscal issuance never
  /// throws into the money flow.
  Future<void> issuePaymentFiscal(
    int paymentId, {
    FiscalConfig? config,
    FiscalCustomer? customer,
    required bool online,
  }) async {
    final issue = _issueFiscal;
    if (issue == null || config == null) {
      return;
    }
    await issue.forPassPayment(
      paymentId,
      config: config,
      customer: customer,
      online: online,
    );
  }

  Future<void> load({int? vehicleId}) async {
    final token = ++_listToken;
    emit(const MonthlyPassesLoading());
    try {
      final results = await Future.wait<Object>([
        _repository.list(vehicleId: vehicleId),
        _repository.pendingPayments(),
        _loadVehicles(),
        _loadTariffs(),
        _loadOffers(),
      ]);
      if (token != _listToken) {
        return;
      }
      final passes = results[0] as List<MonthlyPass>;
      final pending = results[1] as List<MonthlyPassPayment>;
      final loadedVehicles = results[2] as List<Vehicle>;
      final loadedTariffs = results[3] as List<Tariff>;
      final loadedOffers = results[4] as List<PassRenewalOfferSummary>;
      emit(
        MonthlyPassesLoaded(
          monthlyPasses: sortMonthlyPasses(passes),
          pendingPayments: pending,
          tariffs: loadedTariffs,
          offers: {
            for (final offer in loadedOffers) offer.monthlyPassId: offer,
          },
          vehicles: loadedVehicles,
          plates: {
            for (final vehicle in loadedVehicles)
              if (vehicle.id != null) vehicle.id!: vehicle.plate,
          },
        ),
      );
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
  /// registers the money twice.
  Future<void> registerPayment(int id, String method) async {
    if (isWriting) {
      return;
    }
    final attempt = 'payment|$id|$method';
    final key = _paymentKeyFor(attempt);
    final committed = await _submit(
      () => _repository.registerPayment(id, method, idempotencyKey: key),
      action: MonthlyPassAction.payment,
      apply: (loaded) => loaded.copyWith(
        pendingPayments: [
          for (final payment in loaded.pendingPayments)
            if (payment.id != id) payment,
        ],
      ),
    );
    if (committed) {
      _pendingPayment = null;
    }
  }

  /// The pending desk collection and its key (one per logical attempt).
  ({String attempt, String key})? _pendingPayment;

  String _paymentKeyFor(String attempt) {
    final pending = _pendingPayment;
    if (pending != null && pending.attempt == attempt) {
      return pending.key;
    }
    final key = newClientRef();
    _pendingPayment = (attempt: attempt, key: key);
    return key;
  }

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
      }
      final latest = latestOr(current);
      emit(
        (apply?.call(latest) ?? latest).copyWith(
          submission: action == null
              ? const SubmissionIdle()
              : SubmissionSucceeded<Object?>(result),
          lastAction: action,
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
      final passes = await _repository.list();
      final pending = await _repository.pendingPayments();
      final offers = await _repository.renewalOffers();
      final latest = state;
      if (token == _listToken && latest is MonthlyPassesLoaded) {
        emit(
          latest.copyWith(
            monthlyPasses: passes,
            pendingPayments: pending,
            offers: {for (final offer in offers) offer.monthlyPassId: offer},
          ),
        );
      }
    } on Failure {
      // Keep the previous lists; the next load refreshes them.
    }
  }

  /// Best-effort: the offers are a convenience (chips/action).
  Future<List<PassRenewalOfferSummary>> _loadOffers() async {
    try {
      return await _repository.renewalOffers();
    } on Failure {
      return const [];
    }
  }

  /// Best-effort: without vehicles rows fall back to `Vehicle <id>`.
  Future<List<Tariff>> _loadTariffs() async {
    try {
      return await _tariffs?.list() ?? const [];
    } on Failure {
      return const [];
    }
  }

  Future<List<Vehicle>> _loadVehicles() async {
    try {
      return await _vehicles.list();
    } on Failure {
      return const [];
    }
  }
}
