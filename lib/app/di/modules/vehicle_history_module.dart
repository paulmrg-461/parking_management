import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/customer_messages/domain/repositories/customer_message_repository.dart';
import '../../../features/invoicing/application/issue_fiscal_document.dart';
import '../../../features/invoicing/domain/repositories/invoicing_repository.dart';
import '../../../features/vehicle_history/application/vehicle_history_cubit.dart';
import '../../../features/vehicle_history/domain/repositories/vehicle_history_repository.dart';
import '../../../features/vehicle_history/infrastructure/vehicle_history_local_data_source.dart';
import '../../../features/vehicle_history/infrastructure/vehicle_history_remote_data_source.dart';
import '../../../features/vehicle_history/infrastructure/vehicle_history_repository_impl.dart';

void registerVehicleHistoryModule(GetIt sl) {
  sl
    ..registerLazySingleton<VehicleHistoryLocalDataSource>(
      HiveVehicleHistoryLocalDataSource.new,
    )
    ..registerLazySingleton<VehicleHistoryRemoteDataSource>(
      () => SupabaseVehicleHistoryRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<VehicleHistoryRepository>(
      () => VehicleHistoryRepositoryImpl(
        sl<VehicleHistoryRemoteDataSource>(),
        sl<VehicleHistoryLocalDataSource>(),
      ),
    )
    ..registerFactory<VehicleHistoryCubit>(
      () => VehicleHistoryCubit(
        sl<VehicleHistoryRepository>(),
        customerMessages: sl.isRegistered<CustomerMessageRepository>()
            ? sl<CustomerMessageRepository>()
            : null,
        invoicing: sl.isRegistered<InvoicingRepository>()
            ? sl<InvoicingRepository>()
            : null,
        issueFiscalDocument: sl.isRegistered<IssueFiscalDocument>()
            ? sl<IssueFiscalDocument>()
            : null,
      ),
    );
}
