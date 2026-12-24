import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:get_it/get_it.dart';

import '../../../core/config/app_config.dart';
import '../../../core/lot/lot_session.dart';

import '../../../core/sync/sync_outbox.dart';
import '../../../features/settings/application/booking_protection_cubit.dart';
import '../../../features/settings/application/branding_cubit.dart';
import '../../../features/settings/application/settings_cubit.dart';
import '../../../features/settings/domain/repositories/booking_protection_repository.dart';
import '../../../features/settings/domain/repositories/parking_settings_repository.dart';
import '../../../features/settings/infrastructure/booking_protection_remote_data_source.dart';
import '../../../features/settings/infrastructure/booking_protection_repository_impl.dart';
import '../../../features/settings/infrastructure/parking_settings_local_data_source.dart';
import '../../../features/settings/infrastructure/parking_settings_remote_data_source.dart';
import '../../../features/settings/infrastructure/parking_settings_repository_impl.dart';

void registerSettingsModule(GetIt sl) {
  sl
    ..registerLazySingleton<ParkingSettingsLocalDataSource>(
      () => HiveParkingSettingsLocalDataSource(sl<LotSession>()),
    )
    ..registerLazySingleton<ParkingSettingsRemoteDataSource>(
      () => SupabaseParkingSettingsRemoteDataSource(
        sl<SupabaseClient>(),
        sl<LotSession>(),
      ),
    )
    ..registerLazySingleton<ParkingSettingsRepository>(
      () => ParkingSettingsRepositoryImpl(
        sl<ParkingSettingsRemoteDataSource>(),
        sl<ParkingSettingsLocalDataSource>(),
        sl<SyncOutbox>(),
        sl<LotSession>(),
      ),
    )
    ..registerFactory<SettingsCubit>(
      () => SettingsCubit(sl<ParkingSettingsRepository>()),
    )
    ..registerLazySingleton<BookingProtectionRepository>(
      () => BookingProtectionRepositoryImpl(
        SupabaseBookingProtectionRemoteDataSource(sl<SupabaseClient>()),
        sl<ParkingSettingsLocalDataSource>(),
        sl<LotSession>(),
      ),
    )
    ..registerFactory<BookingProtectionCubit>(
      () => BookingProtectionCubit(
        sl<BookingProtectionRepository>(),
        captchaConfigured: sl<AppConfig>().turnstileSiteKey.isNotEmpty,
      ),
    )
    // App-lifetime: shared by chrome, the WhatsApp action and contact page.
    ..registerLazySingleton<BrandingCubit>(
      () => BrandingCubit(sl<ParkingSettingsRepository>()),
    );
}
