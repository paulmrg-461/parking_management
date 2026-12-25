import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:get_it/get_it.dart';

import '../../../core/lot/lot_session.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../features/check_in/application/plate_memory_service.dart';

import '../../../core/sync/pending_photo_storage.dart';
import '../../../core/sync/sync_outbox.dart';
import '../../../features/categories/domain/repositories/category_repository.dart';
import '../../../features/check_in/application/check_in_cubit.dart';
import '../../../features/check_in/application/create_check_in.dart';
import '../../../features/check_in/application/vehicle_lookup_cubit.dart';
import '../../../features/check_in/domain/repositories/check_in_repository.dart';
import '../../../features/check_in/domain/repositories/stored_check_ins.dart';
import '../../../features/check_in/infrastructure/check_in_remote_data_source.dart';
import '../../../features/check_in/infrastructure/check_in_repository_impl.dart';
import '../../../features/check_in/infrastructure/supabase_stored_check_ins.dart';
import '../../../features/vehicles/domain/repositories/vehicle_repository.dart';

void registerCheckInModule(GetIt sl) {
  sl
    ..registerLazySingleton<CheckInRemoteDataSource>(
      () => SupabaseCheckInRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<CheckInRepository>(
      () => CheckInRepositoryImpl(
        sl<CheckInRemoteDataSource>(),
        sl<SyncOutbox>(),
        sl<PendingPhotoStorage>(),
      ),
    )
    ..registerLazySingleton<StoredCheckIns>(
      () => SupabaseStoredCheckIns(sl<SupabaseClient>(), sl<SyncOutbox>()),
    )
    ..registerLazySingleton<CreateCheckIn>(
      () => CreateCheckIn(sl<CheckInRepository>()),
    )
    ..registerFactory<CheckInCubit>(
      () => CheckInCubit(
        sl<CreateCheckIn>(),
        sl<CheckInRepository>(),
        activeLot: () => sl<LotSession>().activeLotId,
        stored: sl<StoredCheckIns>(),
      ),
    )
    ..registerLazySingleton<PlateMemoryService>(
      () => PlateMemoryService(sl<KeyValueStore>()),
    )
    ..registerFactory<VehicleLookupCubit>(
      () =>
          VehicleLookupCubit(sl<VehicleRepository>(), sl<CategoryRepository>()),
    );
}
