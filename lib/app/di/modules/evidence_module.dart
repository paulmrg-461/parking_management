import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/evidence/application/evidence_cubit.dart';
import '../../../features/evidence/application/evidence_link_resolver.dart';
import '../../../features/evidence/domain/repositories/evidence_repository.dart';
import '../../../features/evidence/domain/repositories/session_access_token_repository.dart';
import '../../../features/evidence/domain/repositories/session_evidence_repository.dart';
import '../../../features/evidence/infrastructure/evidence_remote_data_source.dart';
import '../../../features/evidence/infrastructure/evidence_repository_impl.dart';
import '../../../features/evidence/infrastructure/session_access_token_remote_data_source.dart';
import '../../../features/evidence/infrastructure/session_access_token_repository_impl.dart';
import '../../../features/evidence/infrastructure/session_evidence_remote_data_source.dart';
import '../../../features/evidence/infrastructure/session_evidence_repository_impl.dart';

void registerEvidenceModule(GetIt sl) {
  sl
    ..registerLazySingleton<EvidenceRemoteDataSource>(
      () => SupabaseEvidenceRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<EvidenceRepository>(
      () => EvidenceRepositoryImpl(sl<EvidenceRemoteDataSource>()),
    )
    ..registerLazySingleton<SessionEvidenceRemoteDataSource>(
      () => SupabaseSessionEvidenceRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<SessionEvidenceRepository>(
      () =>
          SessionEvidenceRepositoryImpl(sl<SessionEvidenceRemoteDataSource>()),
    )
    ..registerLazySingleton<SessionAccessTokenRemoteDataSource>(
      () => SupabaseSessionAccessTokenRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<SessionAccessTokenRepository>(
      () => SessionAccessTokenRepositoryImpl(
        sl<SessionAccessTokenRemoteDataSource>(),
      ),
    )
    ..registerLazySingleton<EvidenceLinkResolver>(
      () => EvidenceLinkResolver(sl<SessionAccessTokenRepository>()),
    )
    ..registerFactory<EvidenceCubit>(
      () => EvidenceCubit(sl<EvidenceRepository>()),
    );
}
