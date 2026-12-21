import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/failure.dart';
import '../../loyalty/presentation/desk_loyalty_section.dart';
import '../../merchants/presentation/desk_merchant_section.dart';
import '../application/check_out_cubit.dart';
import '../application/desk_options_service.dart';
import '../domain/entities/check_out_preview.dart';

Future<CheckOutPreview> _refresh(CheckOutCubit cubit, int sessionId) async {
  final updated = await cubit.preview(sessionId);
  if (updated == null) {
    throw const NetworkFailure('Unable to refresh the preview');
  }
  return updated;
}

/// Desk agreements: loaded online only (a failure hides the section), and
/// every apply/revoke refreshes the server preview.
Future<MerchantDeskOptions?> merchantDeskOptions(
  BuildContext context,
  int sessionId, {
  DeskOptionsService? desk,
}) async {
  if (desk == null) {
    return null;
  }
  final options = await desk.activeMerchants();
  if (options.isEmpty || !context.mounted) {
    return null;
  }
  final cubit = context.read<CheckOutCubit>();
  return MerchantDeskOptions(
    options: options,
    apply: (merchantId) async {
      await desk.addValidation(merchantId: merchantId, sessionId: sessionId);
      return _refresh(cubit, sessionId);
    },
    revoke: (validationId, reason) async {
      await desk.revokeValidation(validationId: validationId, reason: reason);
      return _refresh(cubit, sessionId);
    },
  );
}

/// Rewards: the section only appears when the preview reports one; the
/// choice refreshes the server preview like the agreements do.
LoyaltyDeskOptions? loyaltyDeskOptions(
  BuildContext context,
  int sessionId,
  CheckOutPreview? preview, {
  DeskOptionsService? desk,
}) {
  if (preview?.quote?.reward == null || desk == null || !desk.hasLoyalty) {
    return null;
  }
  final cubit = context.read<CheckOutCubit>();
  return LoyaltyDeskOptions(
    choose: (choice) async {
      await desk.chooseLoyalty(sessionId: sessionId, choice: choice);
      return _refresh(cubit, sessionId);
    },
  );
}
