import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../customer_messages/domain/repositories/customer_message_repository.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../invoicing/domain/repositories/invoicing_repository.dart';
import '../../plate_scanning/domain/normalize_plate.dart';
import '../domain/entities/vehicle_history.dart';
import '../domain/repositories/vehicle_history_repository.dart';
import 'history_action_result.dart';

enum VehicleHistoryStatus { initial, loading, loaded, failure }

class VehicleHistoryState extends Equatable {
  const VehicleHistoryState({
    this.status = VehicleHistoryStatus.initial,
    this.history,
    this.failure,
  });

  final VehicleHistoryStatus status;
  final VehicleHistory? history;
  final Failure? failure;

  @override
  List<Object?> get props => [status, history, failure];
}

class VehicleHistoryCubit extends ResilientCubit<VehicleHistoryState> {
  VehicleHistoryCubit(
    this._repository, {
    CustomerMessageRepository? customerMessages,
    InvoicingRepository? invoicing,
  }) : _customerMessages = customerMessages,
       _invoicing = invoicing,
       super(const VehicleHistoryState());

  final VehicleHistoryRepository _repository;
  final CustomerMessageRepository? _customerMessages;
  final InvoicingRepository? _invoicing;

  /// Latest search: older answers are dropped.
  int _searchToken = 0;

  /// Whether the site has fiscal invoicing configured.
  bool get canInvoice => _invoicing != null;

  Future<HistoryActionResult<void>> enqueueReceiptWhatsapp({
    required String phone,
    required String plate,
    required String amountLabel,
    required String? ticketNumber,
  }) => _enqueueWhatsapp(
    phone: phone,
    template: 'receipt',
    params: [plate, amountLabel, ticketNumber ?? ''],
  );

  Future<HistoryActionResult<void>> enqueueReadyWhatsapp({
    required String phone,
    required String plate,
  }) => _enqueueWhatsapp(
    phone: phone,
    template: 'vehicle_ready',
    params: [plate],
  );

  Future<HistoryActionResult<void>> _enqueueWhatsapp({
    required String phone,
    required String template,
    required List<String> params,
  }) async {
    final repository = _customerMessages;
    if (repository == null) {
      return const HistoryResultUnavailable();
    }
    try {
      await repository.enqueueWhatsapp(
        phone: phone,
        template: template,
        params: params,
      );
      return const HistoryResultOk<void>(null);
    } on Failure catch (failure) {
      return HistoryResultFailure(failure);
    }
  }

  Future<FiscalDocSummary?> fiscalDocumentFor(int sessionId) async {
    final repository = _invoicing;
    if (repository == null) {
      return null;
    }
    try {
      return await repository.documentForSession(sessionId);
    } on Failure {
      return null;
    }
  }

  Future<HistoryActionResult<FiscalConfig>> fiscalConfig() async {
    final repository = _invoicing;
    if (repository == null) {
      return const HistoryResultUnavailable();
    }
    try {
      return HistoryResultOk(await repository.config());
    } on Failure catch (failure) {
      return HistoryResultFailure(failure);
    }
  }

  Future<HistoryActionResult<FiscalDocSummary>> issueFiscalDocument(
    int sessionId, {
    FiscalCustomer? customer,
  }) async {
    final repository = _invoicing;
    if (repository == null) {
      return const HistoryResultUnavailable();
    }
    try {
      final summary = await repository.issueForSession(
        sessionId,
        customer: customer,
      );
      return HistoryResultOk(summary);
    } on Failure catch (failure) {
      return HistoryResultFailure(failure);
    }
  }

  /// `blacklisted` null keeps the flag; `notes` null keeps the current text
  /// and an empty string clears it.
  Future<void> updateFlags({
    bool? blacklisted,
    String? notes,
    String? ownerPhone,
    String? ownerName,
  }) async {
    final history = state.history;
    if (history == null) {
      return;
    }
    try {
      final flags = await _repository.updateFlags(
        history.plate,
        blacklisted: blacklisted,
        notes: notes,
        ownerPhone: ownerPhone,
        ownerName: ownerName,
      );
      _applyFlags(history.plate, flags);
    } on Failure catch (failure) {
      // Reported even when another plate is on screen by now.
      if (state.history != null) {
        emit(
          VehicleHistoryState(
            status: state.status,
            history: state.history,
            failure: failure,
          ),
        );
      }
    }
  }

  /// Only touches the vehicle the flags belong to.
  void _applyFlags(String plate, VehicleFlags flags) {
    final shown = state.history;
    if (shown == null || shown.plate != plate) {
      return;
    }
    emit(
      VehicleHistoryState(
        status: state.status,
        history: shown.withFlags(
          isBlacklisted: flags.isBlacklisted,
          notes: flags.notes,
          replaceNotes: true,
          ownerPhone: flags.ownerPhone,
          replaceOwnerPhone: true,
          ownerName: flags.ownerName,
          replaceOwnerName: true,
        ),
      ),
    );
  }

  Future<void> search(String rawPlate) async {
    final token = ++_searchToken;
    final String plate;
    try {
      plate = normalizePlate(rawPlate);
    } on Failure catch (failure) {
      emit(
        VehicleHistoryState(
          status: VehicleHistoryStatus.failure,
          history: state.history,
          failure: failure,
        ),
      );
      return;
    }
    emit(
      VehicleHistoryState(
        status: VehicleHistoryStatus.loading,
        history: state.history,
      ),
    );
    try {
      final history = await _repository.lookup(plate);
      if (token != _searchToken) {
        return;
      }
      emit(
        VehicleHistoryState(
          status: VehicleHistoryStatus.loaded,
          history: history,
        ),
      );
    } on Failure catch (failure) {
      if (token != _searchToken) {
        return;
      }
      emit(
        VehicleHistoryState(
          status: VehicleHistoryStatus.failure,
          history: state.history,
          failure: failure,
        ),
      );
    }
  }

  void clear() {
    _searchToken++;
    emit(const VehicleHistoryState());
  }

  /// Drops a one-shot action error without touching the loaded history.
  void clearFailure() {
    if (state.failure != null) {
      emit(VehicleHistoryState(status: state.status, history: state.history));
    }
  }
}
