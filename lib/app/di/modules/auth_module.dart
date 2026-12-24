import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/storage/session_cache_cleaner.dart';
import '../../../core/storage/token_store.dart';
import '../../../core/sync/sync_outbox.dart';
import '../../../core/sync/sync_service.dart';
import '../../../features/categories/application/warm_categories.dart';
import '../../../features/lots/application/lots_cubit.dart';
import '../../../features/settings/application/branding_cubit.dart';
import '../../../features/notifications/infrastructure/push_service.dart';
import '../../../features/auth/application/auth_cubit.dart';
import '../../../features/auth/domain/repositories/auth_repository.dart';
import '../../../features/auth/infrastructure/auth_local_data_source.dart';
import '../../../features/auth/infrastructure/auth_remote_data_source.dart';
import '../../../features/auth/infrastructure/auth_repository_impl.dart';
import '../../../features/auth/infrastructure/caching_auth_local_data_source.dart';
import '../../../features/auth/infrastructure/local_pin_verifier.dart';
import '../../../features/auth/infrastructure/supabase_auth_remote_data_source.dart';

void registerAuthModule(GetIt sl) {
  sl
    ..registerLazySingleton<TokenStore>(SecureTokenStore.new)
    ..registerLazySingleton<CachingAuthLocalDataSource>(
      () =>
          CachingAuthLocalDataSource(HiveAuthLocalDataSource(sl<TokenStore>())),
    )
    // One cached instance serves both the repository and the interceptor.
    ..registerLazySingleton<AuthLocalDataSource>(
      () => sl<CachingAuthLocalDataSource>(),
    )
    ..registerLazySingleton<AuthRemoteDataSource>(
      () => SupabaseAuthRemoteDataSource(sl<SupabaseClient>()),
    )
    ..registerLazySingleton<LocalPinVerifier>(
      () => LocalPinVerifier(SecurePinVerifierStore()),
    )
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        sl<AuthRemoteDataSource>(),
        sl<AuthLocalDataSource>(),
        caches: sl<SessionCacheCleaner>(),
        signOut: () =>
            sl<SupabaseClient>().auth.signOut(scope: SignOutScope.local),
        pins: sl<LocalPinVerifier>(),
      ),
    )
    ..registerLazySingleton<AuthCubit>(
      () => AuthCubit(
        sl<AuthRepository>(),
        // Every hook resolves lazily to avoid a DI cycle through SyncService.
        AuthHooks(
          // Awaited before the session is exposed: selects the active lot so
          // the first request carries the mandatory x-lot-id header.
          sessionReady: () => sl<LotsCubit>().load(),
          // After login AND cold-start restore; each step runs even if an
          // earlier one fails.
          signedIn: {
            // Not awaited: a slow network must not hold back the sync.
            'offline categories': () async => unawaited(sl<WarmCategories>()()),
            'sync flush': () => sl<SyncService>().flush(),
            'push start': () => sl<PushService>().start(),
            'branding': () => sl<BrandingCubit>().load(),
          },
          signingOut: {'push stop': () => sl<PushService>().stop()},
          // The outbox is user-scoped: this is the signed-in user's backlog.
          pendingWork: () async =>
              (await sl<SyncOutbox>().listPending()).length,
        ),
      ),
    );
}
