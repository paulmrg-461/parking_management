import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config/app_config.dart';
import '../../core/storage/key_value_store.dart';
import '../../core/lot/lot_context.dart';
import '../../core/network/resilient_http_client.dart';
import '../../core/observability/error_reporter.dart';
import '../../core/storage/local_copy.dart';
import '../../core/storage/secure_supabase_storage.dart';
import '../../core/storage/stored_boxes.dart';
import '../../core/sync/sync_service.dart';
import '../../features/auth/application/auth_cubit.dart';
import '../../features/auth/infrastructure/auth_local_data_source.dart';
import 'auth_state_sync.dart';
import 'modules/audit_module.dart';
import 'modules/auth_module.dart';
import 'modules/categories_module.dart';
import 'modules/check_in_module.dart';
import 'modules/check_out_module.dart';
import 'modules/core_module.dart';
import 'modules/customer_messages_module.dart';
import 'modules/lots_module.dart';
import 'modules/lpr_module.dart';
import 'modules/barrier_module.dart';
import 'modules/bay_sensors_module.dart';
import 'modules/monthly_passes_module.dart';
import 'modules/notifications_module.dart';
import 'modules/observability_module.dart';
import 'modules/online_payments_module.dart';
import 'modules/merchants_module.dart';
import 'modules/pricing_module.dart';
import 'modules/loyalty_module.dart';
import 'modules/invoicing_module.dart';
import 'modules/report_assistant_module.dart';
import 'modules/damage_comparison_module.dart';
import 'modules/devices_module.dart';
import 'modules/pass_renewal_module.dart';
import 'modules/plate_scanning_module.dart';
import 'modules/platform_module.dart';
import 'modules/receipt_printing_module.dart';
import 'modules/reports_module.dart';
import 'modules/evidence_module.dart';
import 'modules/feedback_module.dart';
import 'modules/policies_module.dart';
import 'modules/public_booking_module.dart';
import 'modules/anomalies_module.dart';
import 'modules/waitlist_module.dart';
import 'modules/records_module.dart';
import 'modules/reservations_module.dart';
import 'modules/spots_module.dart';
import 'modules/settings_module.dart';
import 'modules/shifts_module.dart';
import 'modules/sync_module.dart';
import 'modules/tariffs_module.dart';
import 'modules/users_module.dart';
import '../../core/storage/hive_encryption.dart';
import 'modules/vehicle_history_module.dart';
import 'modules/vehicles_module.dart';

final GetIt serviceLocator = GetIt.instance;

/// What a test harness swaps at the network edge so it can boot the real
/// composition root; production passes nothing.
class BootOverrides {
  const BootOverrides({this.config, this.httpClient, this.realtimeTransport});

  final AppConfig? config;
  final http.Client? httpClient;
  final WebSocketTransport? realtimeTransport;
}

/// Composition root: every registration is lazy, so module order only
/// matters for readability. Platform-specific adapters (camera, OCR,
/// pending-photo storage) come from [registerPlatformModule], resolved per
/// platform through a conditional import.
Future<void> configureDependencies([
  BootOverrides overrides = const BootOverrides(),
]) async {
  final config = overrides.config ?? AppConfig.fromEnvironment();
  if (!config.supabaseAuthEnabled) {
    throw StateError(
      'Supabase is required: pass --dart-define=SUPABASE_URL=... '
      'and --dart-define=SUPABASE_ANON_KEY=...',
    );
  }
  registerAllModules(serviceLocator, config);
  // Every Hive box is encrypted with a key from the platform secret store.
  // Configured before the first box opens (the Supabase boot below reads the
  // cached session). On an insecure web origin the key is unavailable and the
  // boxes stay plain, which the vault logs once.
  final vault = HiveVault(
    SecureStorageHiveKeyProvider(PlatformSecretStore()),
    rebuildable: rebuildableBoxes,
  );
  configureHiveVault(vault);
  // Hive must know its path before anything opens a box: the Supabase boot
  // below clears a stale cached session, which reads `auth` through Hive.
  await serviceLocator<KeyValueStore>().init();
  await _initSupabase(config, overrides);
  // An unreadable box may be queued work nobody will see again: tell the admin.
  vault.reportTo(
    (error) => unawaited(
      serviceLocator<ErrorReporter>().report(
        error,
        null,
        context: {'kind': 'storage', 'box': error.box},
      ),
    ),
  );
}

/// Boots GoTrue and keeps the cached bearer token fresh: Supabase rotates
/// access tokens in the background, so the Hive snapshot is rewritten; a
/// GoTrue sign-out of a live session surfaces as an expired session.
Future<void> _initSupabase(AppConfig config, BootOverrides overrides) async {
  final transport = ResilientHttpClient(overrides.httpClient ?? http.Client());
  final supabase = await Supabase.initialize(
    url: config.supabaseUrl,
    anonKey: config.supabaseAnonKey,
    httpClient: transport,
    realtimeClientOptions: RealtimeClientOptions(
      transport: overrides.realtimeTransport,
    ),
    authOptions: FlutterAuthClientOptions(
      // Keychain/Keystore on mobile. On the web `flutter_secure_storage`
      // needs a secure context (HTTPS or localhost): over plain HTTP on the
      // LAN its WebCrypto calls are unavailable and the login hangs, so the
      // browser falls back to gotrue's localStorage store.
      localStorage: kIsWeb ? null : SecureSupabaseStorage(),
    ),
  );
  serviceLocator.registerSingleton<SupabaseClient>(supabase.client);
  final auth = supabase.client.auth;
  transport.renewToken = () async => auth.currentSession == null
      ? null
      : (await auth.refreshSession()).session?.accessToken;
  // This build sends row versions on table writes, so a lot that turns on
  // `row_version_required` keeps working. Set before the lot header so both
  // survive the map rebuild below. A header added here must also be allowed by
  // the functions' preflight (`supabase/volumes/functions/_shared/cors.ts`).
  supabase.client.headers = {
    ...supabase.client.headers,
    'x-versioned-write': '1',
  };
  // The active lot travels as a header on every request; the client validates
  // membership server-side, so a stale value only fails closed.
  final lotContext = serviceLocator<LotContext>();
  lotContext.onApplied((lotId) {
    final headers = {...supabase.client.headers};
    if (lotId == null) {
      headers.remove('x-lot-id');
    } else {
      headers['x-lot-id'] = '$lotId';
    }
    supabase.client.headers = headers;
  });
  lotContext.restore();
  // Hive and the SDK must agree on whether there is a session; a stale Hive
  // token without an SDK session would make every query unauthenticated.
  if (supabase.client.auth.currentSession == null) {
    await keepCopy(serviceLocator<AuthLocalDataSource>().clearSession);
  }
  final authSync = AuthStateSync(
    serviceLocator<AuthLocalDataSource>(),
    () => serviceLocator<AuthCubit>().sessionExpired(),
    onRenewed: () => serviceLocator<SyncService>().onEnqueued(),
  );
  // The SDK also sends every renewal that failed for lack of network through
  // this stream; the calls that needed the token report it themselves.
  supabase.client.auth.onAuthStateChange.listen(
    authSync.handle,
    onError: (Object _) {},
  );
}

/// Registers every module into [sl] without touching storage (testable).
void registerAllModules(GetIt sl, AppConfig config) {
  registerCoreModule(sl, config);
  registerCustomerMessagesModule(sl);
  registerPlatformModule(sl);
  registerAuthModule(sl);
  registerAuditModule(sl);
  registerUsersModule(sl);
  registerCategoriesModule(sl);
  registerTariffsModule(sl);
  registerVehiclesModule(sl);
  registerVehicleHistoryModule(sl);
  registerPlateScanningModule(sl);
  registerReceiptPrintingModule(sl);
  registerCheckInModule(sl);
  registerCheckOutModule(sl);
  registerLotsModule(sl);
  registerMonthlyPassesModule(sl);
  registerNotificationsModule(sl);
  registerObservabilityModule(sl);
  registerReportsModule(sl);
  registerReservationsModule(sl);
  registerRecordsModule(sl);
  registerPoliciesModule(sl);
  registerEvidenceModule(sl);
  registerOnlinePaymentsModule(sl);
  registerPassRenewalModule(sl);
  registerMerchantsModule(sl);
  registerPricingModule(sl);
  registerLoyaltyModule(sl);
  registerInvoicingModule(sl);
  registerReportAssistantModule(sl);
  registerDamageComparisonModule(sl);
  registerDevicesModule(sl);
  registerLprModule(sl);
  registerBarrierModule(sl);
  registerBaySensorsModule(sl);
  registerPublicBookingModule(sl);
  registerWaitlistModule(sl);
  registerAnomaliesModule(sl);
  registerFeedbackModule(sl);
  registerSpotsModule(sl);
  registerSettingsModule(sl);
  registerShiftsModule(sl);
  registerSyncModule(sl);
}
