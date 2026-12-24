import '../../loyalty/presentation/desk_loyalty_section.dart';
import '../../merchants/presentation/desk_merchant_section.dart';
import '../application/check_out_flow_cubit.dart';

/// Agreements of the settlement dialog; null hides the section.
MerchantDeskOptions? merchantDeskOptions(
  CheckOutFlowCubit flow,
  CheckOutFlowReady ready,
) => ready.merchants.isEmpty
    ? null
    : MerchantDeskOptions(
        options: ready.merchants,
        apply: flow.applyMerchant,
        revoke: flow.revokeMerchant,
      );

/// Rewards: the section only appears when the preview reports one.
LoyaltyDeskOptions? loyaltyDeskOptions(
  CheckOutFlowCubit flow,
  CheckOutFlowReady ready,
) => ready.offersReward ? LoyaltyDeskOptions(choose: flow.chooseLoyalty) : null;
