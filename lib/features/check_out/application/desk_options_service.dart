import '../../../core/error/failure.dart';
import '../../loyalty/domain/entities/loyalty_choice.dart';
import '../../loyalty/domain/repositories/loyalty_repository.dart';
import '../../merchants/domain/entities/merchant.dart';
import '../../merchants/domain/repositories/merchant_repository.dart';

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
  }) async {
    final repository = _merchants;
    if (repository == null) return;
    await repository.addValidation(
      merchantId: merchantId,
      sessionId: sessionId,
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
}
