import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/di/injection.dart';
import '../../../core/error/failure.dart';
import '../../loyalty/domain/repositories/loyalty_repository.dart';
import '../../loyalty/presentation/desk_loyalty_section.dart';
import '../../merchants/domain/entities/merchant.dart';
import '../../merchants/domain/repositories/merchant_repository.dart';
import '../../merchants/presentation/desk_merchant_section.dart';
import '../application/check_out_cubit.dart';
import '../domain/entities/check_out_preview.dart';

/// Desk agreements: loaded online only (a failure hides the section), and
/// every apply/revoke refreshes the server preview.
Future<MerchantDeskOptions?> merchantDeskOptions(
  BuildContext context,
  int sessionId,
) async {
  if (!serviceLocator.isRegistered<MerchantRepository>()) {
    return null;
  }
  final repository = serviceLocator<MerchantRepository>();
  final List<Merchant> options;
  try {
    options = await repository.listActive();
  } on Failure {
    return null;
  }
  if (options.isEmpty || !context.mounted) {
    return null;
  }
  final cubit = context.read<CheckOutCubit>();

  Future<CheckOutPreview> refresh() async {
    final updated = await cubit.preview(sessionId);
    if (updated == null) {
      throw const NetworkFailure('Unable to refresh the preview');
    }
    return updated;
  }

  return MerchantDeskOptions(
    options: options,
    apply: (merchantId) async {
      await repository.addValidation(
        merchantId: merchantId,
        sessionId: sessionId,
      );
      return refresh();
    },
    revoke: (validationId, reason) async {
      await repository.revokeValidation(
        validationId: validationId,
        reason: reason,
      );
      return refresh();
    },
  );
}

/// Rewards: the section only appears when the preview reports one; the
/// choice refreshes the server preview like the agreements do.
LoyaltyDeskOptions? loyaltyDeskOptions(
  BuildContext context,
  int sessionId,
  CheckOutPreview? preview,
) {
  if (preview?.quote?.reward == null ||
      !serviceLocator.isRegistered<LoyaltyRepository>()) {
    return null;
  }
  final repository = serviceLocator<LoyaltyRepository>();
  final cubit = context.read<CheckOutCubit>();
  return LoyaltyDeskOptions(
    choose: (choice) async {
      await repository.choose(sessionId: sessionId, choice: choice);
      final updated = await cubit.preview(sessionId);
      if (updated == null) {
        throw const NetworkFailure('Unable to refresh the preview');
      }
      return updated;
    },
  );
}
