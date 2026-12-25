import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:get_it/get_it.dart';

import '../../../core/lot/lot_session.dart';
import '../../../core/network/connectivity_cubit.dart';
import '../../../core/qr/qr_decoder.dart';
import '../../../core/storage/key_value_store.dart';

import '../../../core/sync/sync_outbox.dart';
import '../../../features/auth/domain/entities/user.dart';
import '../../../features/auth/infrastructure/auth_local_data_source.dart';
import '../../../features/check_out/application/check_out_cubit.dart';
import '../../../features/check_out/application/check_out_flow_cubit.dart';
import '../../../features/check_out/application/check_out_follow_up.dart';
import '../../../features/check_out/application/check_out_preferences.dart';
import '../../../features/check_out/application/check_out_vehicle.dart';
import '../../../features/check_out/application/desk_options_service.dart';
import '../../../features/check_out/domain/repositories/check_out_repository.dart';
import '../../../features/check_out/domain/repositories/held_charge_store.dart';
import '../../../features/check_out/infrastructure/check_out_remote_data_source.dart';
import '../../../features/check_out/infrastructure/check_out_repository_impl.dart';
import '../../../features/check_out/infrastructure/hive_held_charge_store.dart';
import '../../../features/damage_comparison/application/attach_exit_evidence.dart';
import '../../../features/evidence/application/evidence_link_resolver.dart';
import '../../../features/feedback/application/feedback_link_resolver.dart';
import '../../../features/home/application/dashboard_cubit.dart';
import '../../../features/home/domain/repositories/dashboard_cache.dart';
import '../../../features/home/infrastructure/hive_dashboard_cache.dart';
import '../../../features/invoicing/application/fiscal_config_loader.dart';
import '../../../features/invoicing/application/issue_fiscal_document.dart';
import '../../../features/invoicing/domain/repositories/invoicing_repository.dart';
import '../../../features/lots/application/effective_role_cubit.dart';
import '../../../features/loyalty/domain/repositories/loyalty_repository.dart';
import '../../../features/merchants/domain/repositories/merchant_repository.dart';

void registerCheckOutModule(GetIt sl) {
  sl
    ..registerLazySingleton<CheckOutRemoteDataSource>(
      () => SupabaseCheckOutRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<CheckOutRepository>(
      () => CheckOutRepositoryImpl(
        sl<CheckOutRemoteDataSource>(),
        sl<SyncOutbox>(),
      ),
    )
    ..registerLazySingleton<CheckOutVehicle>(
      () => CheckOutVehicle(sl<CheckOutRepository>()),
    )
    ..registerLazySingleton<DashboardCache>(
      () => HiveDashboardCache(sl<KeyValueStore>(), sl<LotSession>()),
    )
    ..registerFactory<DashboardCubit>(
      () => DashboardCubit(
        sl<CheckOutRepository>(),
        activeLot: () => sl<LotSession>().activeLotId,
        cache: sl<DashboardCache>(),
      ),
    )
    ..registerLazySingleton<QrDecoder>(ZxingQrDecoder.new)
    ..registerFactory<CheckOutCubit>(
      () => CheckOutCubit(sl<CheckOutVehicle>(), sl<CheckOutRepository>()),
    );
  _registerCheckOutFlow(sl);
}

void _registerCheckOutFlow(GetIt sl) {
  bool isOnline() => sl<ConnectivityCubit>().state;
  sl
    ..registerFactory<DeskOptionsService>(
      () => DeskOptionsService(
        merchants: sl<MerchantRepository>(),
        loyalty: sl<LoyaltyRepository>(),
      ),
    )
    ..registerFactory<CheckOutFollowUp>(
      () => CheckOutFollowUp(
        desk: sl<DeskOptionsService>(),
        attachEvidence: sl<AttachExitEvidence>(),
        issueFiscal: sl<IssueFiscalDocument>(),
        evidenceLinks: sl<EvidenceLinkResolver>(),
        feedbackLinks: sl<FeedbackLinkResolver>(),
        isOnline: isOnline,
      ),
    )
    ..registerLazySingleton<HeldChargeStore>(
      () => HiveHeldChargeStore(
        () async =>
            (await sl<AuthLocalDataSource>().readSession())?.user.username,
      ),
    )
    // Shares the page's CheckOutCubit, which owns the list and the payment.
    ..registerFactoryParam<CheckOutFlowCubit, CheckOutCubit, void>(
      (sessions, _) => CheckOutFlowCubit(
        sessions: sessions,
        desk: sl<DeskOptionsService>(),
        followUp: sl<CheckOutFollowUp>(),
        activeLot: () => sl<LotSession>().activeLotId,
        fiscalConfig: FiscalConfigLoader(sl<InvoicingRepository>()),
        preferences: CheckOutPreferences(sl<KeyValueStore>()),
        heldCharges: sl<HeldChargeStore>(),
        isOnline: isOnline,
        isLotAdmin: () => sl<EffectiveRoleCubit>().resolve() == UserRole.admin,
      ),
    );
}
