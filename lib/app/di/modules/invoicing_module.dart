import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/lot/lot_session.dart';
import '../../../core/sync/sync_outbox.dart';
import '../../../features/invoicing/application/invoicing_cubit.dart';
import '../../../features/invoicing/application/issue_fiscal_document.dart';
import '../../../features/invoicing/domain/repositories/invoicing_repository.dart';
import '../../../features/invoicing/infrastructure/invoicing_remote_data_source.dart';
import '../../../features/invoicing/infrastructure/invoicing_repository_impl.dart';

/// Electronic invoicing: the admin screen and the post-check-out issuance.
/// Inert while the lot keeps `mode = 'off'`. Online only, except the customer of
/// an invoice that could not be issued, which waits in the outbox.
void registerInvoicingModule(GetIt sl) {
  sl
    ..registerLazySingleton<InvoicingRemoteDataSource>(
      () => SupabaseInvoicingRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<InvoicingRepository>(
      () => InvoicingRepositoryImpl(
        sl<InvoicingRemoteDataSource>(),
        sl<SyncOutbox>(),
      ),
    )
    ..registerFactory<IssueFiscalDocument>(
      () => IssueFiscalDocument(
        sl<InvoicingRepository>(),
        activeLot: () => sl<LotSession>().activeLotId,
      ),
    )
    ..registerFactory<InvoicingCubit>(
      () => InvoicingCubit(sl<InvoicingRepository>()),
    );
}
