import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:get_it/get_it.dart';

import '../../../core/lot/lot_session.dart';

import '../../../features/customer_messages/domain/repositories/customer_message_repository.dart';
import '../../../features/invoicing/application/issue_fiscal_document.dart';
import '../../../features/invoicing/domain/repositories/invoicing_repository.dart';
import '../../../features/monthly_passes/application/monthly_passes_cubit.dart';
import '../../../features/monthly_passes/domain/repositories/monthly_pass_repository.dart';
import '../../../features/monthly_passes/domain/repositories/pass_receipts.dart';
import '../../../features/monthly_passes/domain/repositories/stored_pass_payments.dart';
import '../../../features/monthly_passes/infrastructure/monthly_pass_local_data_source.dart';
import '../../../features/monthly_passes/infrastructure/monthly_pass_remote_data_source.dart';
import '../../../features/monthly_passes/infrastructure/monthly_pass_repository_impl.dart';
import '../../../features/monthly_passes/infrastructure/supabase_pass_receipts.dart';
import '../../../features/monthly_passes/infrastructure/supabase_stored_pass_payments.dart';
import '../../../features/tariffs/domain/repositories/tariff_repository.dart';
import '../../../features/vehicles/domain/repositories/vehicle_repository.dart';

void registerMonthlyPassesModule(GetIt sl) {
  sl
    ..registerLazySingleton<MonthlyPassLocalDataSource>(
      () => HiveMonthlyPassLocalDataSource(sl<LotSession>()),
    )
    ..registerLazySingleton<MonthlyPassRemoteDataSource>(
      () => SupabaseMonthlyPassRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<MonthlyPassRepository>(
      () => MonthlyPassRepositoryImpl(
        sl<MonthlyPassRemoteDataSource>(),
        sl<MonthlyPassLocalDataSource>(),
        sl<LotSession>(),
      ),
    )
    ..registerLazySingleton<StoredPassPayments>(
      () => SupabaseStoredPassPayments(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<PassReceipts>(
      () => SupabasePassReceipts(sl<SupabaseClient>()),
    )
    ..registerFactory<MonthlyPassesCubit>(
      () => MonthlyPassesCubit(
        sl<MonthlyPassRepository>(),
        sl<VehicleRepository>(),
        tariffs: sl<TariffRepository>(),
        storedPayments: sl<StoredPassPayments>(),
        receipts: sl<PassReceipts>(),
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
