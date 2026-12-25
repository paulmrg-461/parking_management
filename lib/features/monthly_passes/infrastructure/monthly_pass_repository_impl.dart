import '../../../core/error/failure.dart';
import '../../../core/lot/lot_session.dart';
import '../../../core/storage/local_copy.dart';
import '../domain/commands/create_monthly_pass_command.dart';
import '../domain/commands/update_monthly_pass_command.dart';
import '../domain/entities/monthly_pass.dart';
import '../domain/entities/monthly_pass_payment.dart';
import '../domain/entities/pass_renewal_offer_summary.dart';
import '../domain/repositories/monthly_pass_repository.dart';
import 'monthly_pass_local_data_source.dart';
import 'monthly_pass_remote_data_source.dart';

class MonthlyPassRepositoryImpl implements MonthlyPassRepository {
  MonthlyPassRepositoryImpl(this._remote, this._local, this._lots);

  final MonthlyPassRemoteDataSource _remote;
  final MonthlyPassLocalDataSource _local;
  final LotSession _lots;

  @override
  Future<List<MonthlyPass>> list({int? vehicleId}) async {
    final lotId = _lots.activeLotId;
    try {
      final monthlyPasses = await _remote.list(vehicleId: vehicleId);
      // `cacheAll` replaces the whole active lot, so a filtered read must not
      // use it, nor an answer that arrives after a change of lot.
      if (vehicleId == null && _lots.activeLotId == lotId) {
        await keepCopy(() => _local.cacheAll(monthlyPasses));
      }
      return monthlyPasses;
    } on NetworkFailure {
      return _readCached(vehicleId);
    }
  }

  Future<List<MonthlyPass>> _readCached(int? vehicleId) async {
    final cached =
        await readCopy(_local.readAll) ?? (throw const NetworkFailure());
    return vehicleId == null
        ? cached
        : cached.where((pass) => pass.vehicleId == vehicleId).toList();
  }

  @override
  Future<MonthlyPass> create(CreateMonthlyPassCommand command) async {
    return _remote.create(_toCreatePayload(command));
  }

  @override
  Future<MonthlyPass> update(UpdateMonthlyPassCommand command) async {
    return _remote.update(command.id, _toUpdatePayload(command));
  }

  @override
  Future<void> delete(int id) async {
    await _remote.delete(id);
  }

  @override
  Future<List<MonthlyPassPayment>> pendingPayments() =>
      _remote.pendingPayments();

  @override
  Future<MonthlyPassPayment> registerPayment(
    int id,
    String method, {
    String? idempotencyKey,
  }) => _remote.registerPayment(id, method, idempotencyKey: idempotencyKey);

  @override
  Future<List<PassRenewalOfferSummary>> renewalOffers() async {
    try {
      return await _remote.renewalOffers();
    } on NetworkFailure {
      // Best effort: the chips are a convenience, the list still renders.
      return const [];
    }
  }

  @override
  Future<bool> sendRenewalLink(int passId) => _remote.sendRenewalLink(passId);

  Map<String, dynamic> _toCreatePayload(CreateMonthlyPassCommand command) => {
    'vehicle_id': command.vehicleId,
    'start_date': _formatDate(command.startDate),
    'end_date': _formatDate(command.endDate),
    'amount': command.amount,
    'auto_renew': command.autoRenew,
    'auto_renew_payment_method': command.autoRenewPaymentMethod,
  };

  Map<String, dynamic> _toUpdatePayload(UpdateMonthlyPassCommand command) => {
    if (command.startDate != null)
      'start_date': _formatDate(command.startDate!),
    if (command.endDate != null) 'end_date': _formatDate(command.endDate!),
    if (command.amount != null) 'amount': command.amount,
    if (command.active != null) 'active': command.active,
    if (command.autoRenew != null) 'auto_renew': command.autoRenew,
    if (command.autoRenewPaymentMethod != null)
      'auto_renew_payment_method': command.autoRenewPaymentMethod,
  };

  static String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
