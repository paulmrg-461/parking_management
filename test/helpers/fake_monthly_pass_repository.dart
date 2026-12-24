import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/monthly_passes/domain/commands/create_monthly_pass_command.dart';
import 'package:parking_management/features/monthly_passes/domain/commands/update_monthly_pass_command.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass_payment.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/pass_renewal_offer_summary.dart';
import 'package:parking_management/features/monthly_passes/domain/repositories/monthly_pass_repository.dart';

final samplePass = MonthlyPass(
  id: 1,
  vehicleId: 1,
  startDate: DateTime(2026, 1, 1),
  endDate: DateTime(2026, 1, 31),
  amount: 100000,
);

final samplePayment = MonthlyPassPayment(
  id: 7,
  monthlyPassId: 1,
  vehicleId: 1,
  plate: 'ABC123',
  startDate: DateTime(2026, 1, 1),
  endDate: DateTime(2026, 1, 31),
  amount: 100000,
  paymentMethod: 'cash',
  status: 'pending',
  dueDate: DateTime(2026, 1, 1),
);

class FakeMonthlyPassRepository implements MonthlyPassRepository {
  List<MonthlyPass> passes = [samplePass];
  Failure? listError;
  Failure? writeError;
  final List<int> deleted = [];
  final List<UpdateMonthlyPassCommand> updates = [];
  CreateMonthlyPassCommand? created;
  List<MonthlyPassPayment> pending = const [];
  final List<int> paid = [];

  /// Idempotency keys received by [registerPayment], in call order.
  final List<String?> paymentKeys = [];

  /// Holds every pass write (create/update/delete) until completed.
  Future<void>? writeGate;

  /// Writes received, in call order (a double tap shows up here).
  int createCalls = 0;
  int updateCalls = 0;
  int deleteCalls = 0;

  /// Holds [registerPayment] until completed.
  Future<void>? paymentGate;
  Future<void>? listGate;
  Future<void>? pendingGate;
  int listCalls = 0;
  int pendingCalls = 0;
  List<PassRenewalOfferSummary> offers = const [];
  Failure? offersError;
  Failure? linkError;
  final List<int> renewalLinks = [];
  bool linkQueued = true;
  int offersCalls = 0;

  @override
  Future<List<MonthlyPass>> list({int? vehicleId}) async {
    listCalls++;
    await listGate;
    if (listError != null) {
      throw listError!;
    }
    return [
      for (final pass in passes)
        if (vehicleId == null || pass.vehicleId == vehicleId) pass,
    ];
  }

  @override
  Future<MonthlyPass> create(CreateMonthlyPassCommand command) async {
    createCalls++;
    await writeGate;
    _throwIfWriteFails();
    created = command;
    final pass = MonthlyPass(
      id: 2,
      vehicleId: command.vehicleId,
      startDate: command.startDate,
      endDate: command.endDate,
      amount: command.amount,
    );
    passes.add(pass);
    return pass;
  }

  @override
  Future<MonthlyPass> update(UpdateMonthlyPassCommand command) async {
    updateCalls++;
    await writeGate;
    _throwIfWriteFails();
    updates.add(command);
    return samplePass;
  }

  @override
  Future<void> delete(int id) async {
    deleteCalls++;
    await writeGate;
    _throwIfWriteFails();
    deleted.add(id);
  }

  @override
  Future<List<MonthlyPassPayment>> pendingPayments() async {
    pendingCalls++;
    await pendingGate;
    _throwIfWriteFails();
    return pending;
  }

  @override
  Future<MonthlyPassPayment> registerPayment(
    int id,
    String method, {
    String? idempotencyKey,
  }) async {
    paymentKeys.add(idempotencyKey);
    await paymentGate;
    _throwIfWriteFails();
    paid.add(id);
    final payment = pending.firstWhere((p) => p.id == id);
    pending = [
      for (final p in pending)
        if (p.id != id) p,
    ];
    return payment;
  }

  void _throwIfWriteFails() {
    if (writeError != null) {
      throw writeError!;
    }
  }

  @override
  Future<List<PassRenewalOfferSummary>> renewalOffers() async {
    offersCalls++;
    final error = offersError;
    if (error != null) {
      throw error;
    }
    return List.of(offers);
  }

  @override
  Future<bool> sendRenewalLink(int passId) async {
    _throwIfWriteFails();
    final error = linkError;
    if (error != null) {
      throw error;
    }
    renewalLinks.add(passId);
    return linkQueued;
  }
}
