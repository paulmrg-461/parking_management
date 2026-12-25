import 'dart:async';

import 'package:get_it/get_it.dart';

import '../../../core/config/app_config.dart';
import '../../../core/observability/error_reporter.dart';
import '../../../core/network/connectivity_cubit.dart';
import '../../../core/network/connectivity_service.dart';
import '../../../core/storage/hive_key_value_store.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/l10n/locale_cubit.dart';
import '../../../core/security/auto_lock_cubit.dart';
import '../../../core/storage/session_cache_cleaner.dart';
import '../../../core/theme/theme_cubit.dart';
import '../../../core/sync/notifying_sync_outbox.dart';
import '../../../core/sync/sync_outbox.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/sync/user_scoped_sync_outbox.dart';
import '../../../features/auth/infrastructure/auth_local_data_source.dart';

void registerCoreModule(GetIt sl, AppConfig config) {
  sl
    ..registerLazySingleton<AppConfig>(() => config)
    ..registerLazySingleton<KeyValueStore>(HiveKeyValueStore.new)
    ..registerLazySingleton<ThemeCubit>(() => ThemeCubit(sl<KeyValueStore>()))
    ..registerLazySingleton<LocaleCubit>(() => LocaleCubit(sl<KeyValueStore>()))
    ..registerLazySingleton<AutoLockCubit>(
      () => AutoLockCubit(sl<KeyValueStore>()),
    )
    ..registerLazySingleton<ConnectivityService>(ConnectivityPlusService.new)
    ..registerLazySingleton<ConnectivityCubit>(
      () => ConnectivityCubit(sl<ConnectivityService>()),
    )
    // Every enqueue kicks a drain; SyncService is resolved lazily because it
    // depends on this outbox. Entries are stamped with, and replayed only
    // for, the signed-in user.
    ..registerLazySingleton<SyncOutbox>(
      () => NotifyingSyncOutbox(
        UserScopedSyncOutbox(
          HiveSyncOutbox(
            onUnreadable: (error) => unawaited(
              sl<ErrorReporter>().report(
                error,
                null,
                context: {'kind': 'storage', 'box': 'sync_outbox'},
              ),
            ),
          ),
          () async =>
              (await sl<AuthLocalDataSource>().readSession())?.user.username,
        ),
        () => sl<SyncService>().onEnqueued(),
      ),
    )
    ..registerLazySingleton<SessionCacheCleaner>(SessionCacheCleaner.new);
}
