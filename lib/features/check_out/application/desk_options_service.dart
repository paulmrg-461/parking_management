import '../../../core/error/failure.dart';
import '../../loyalty/domain/entities/loyalty_status.dart';
import '../../loyalty/domain/entities/loyalty_choice.dart';
import '../../loyalty/domain/repositories/loyalty_repository.dart';
import '../../merchants/domain/entities/merchant.dart';
import '../../merchants/domain/repositories/merchant_repository.dart';
import 'best_effort.dart';

/// Desk agreements and rewards for the settlement dialog. Both repositories
/// are optional (a lot without the feature gets no section) and a failing
/// merchant list hides the section instead of blocking the check-out.
class DeskOptionsService {
  DeskOptionsService({
    MerchantRepository? merchants,
    LoyaltyRepository? loyalty,
  }) : _merchants = merchants,
       _loyalty = loyalty;

  final MerchantRepository? _merchants;
  final LoyaltyRepository? _loyalty;

  static const _minPlateLength = 3;

  bool get hasLoyalty => _loyalty != null;

  Future<List<Merchant>> activeMerchants() async {
    final repository = _merchants;
    if (repository == null) {
      return const [];
    }
    try {
      return await repository.listActive();
    } on Failure {
      return const [];
    }
  }

  Future<void> addValidation({
    required int merchantId,
    required int sessionId,
    required String idempotencyKey,
  }) async {
    final repository = _merchants;
    if (repository == null) return;
    await repository.addValidation(
      merchantId: merchantId,
      sessionId: sessionId,
      idempotencyKey: idempotencyKey,
    );
  }

  Future<void> revokeValidation({
    required int validationId,
    required String reason,
  }) async {
    final repository = _merchants;
    if (repository == null) return;
    await repository.revokeValidation(
      validationId: validationId,
      reason: reason,
    );
  }

  Future<void> chooseLoyalty({
    required int sessionId,
    required LoyaltyChoice choice,
  }) async {
    final repository = _loyalty;
    if (repository == null) return;
    await repository.choose(sessionId: sessionId, choice: choice);
  }

  /// Progress of the plate for the receipt; null when the program is off or
  /// cannot be read.
  Future<LoyaltyStatus?> loyaltyStatus(String plate) async {
    final repository = _loyalty;
    final normalized = plate.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (repository == null || normalized.length < _minPlateLength) {
      return null;
    }
    final status = await bestEffort(() => repository.status(normalized));
    return status != null && status.enabled ? status : null;
  }
}
