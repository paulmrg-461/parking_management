import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:parking_management/app/app.dart';
import 'package:parking_management/app/di/hive_registrar.g.dart';
import 'package:parking_management/app/di/injection.dart';
import 'package:parking_management/core/config/app_config.dart';
import 'package:parking_management/core/l10n/l10n.dart';
import 'package:parking_management/core/l10n/locale_cubit.dart';
import 'package:parking_management/core/network/connectivity_cubit.dart';
import 'package:parking_management/core/network/connectivity_service.dart';
import 'package:parking_management/core/security/auto_lock_cubit.dart';
import 'package:parking_management/core/storage/hive_encryption.dart';
import 'package:parking_management/core/sync/sync_service.dart';
import 'package:parking_management/core/sync/sync_status_cubit.dart';
import 'package:parking_management/core/theme/theme_cubit.dart';
import 'package:parking_management/features/auth/application/auth_cubit.dart';
import 'package:parking_management/features/lots/application/effective_role_cubit.dart';
import 'package:parking_management/features/lots/application/lots_cubit.dart';
import 'package:parking_management/features/plate_scanning/domain/ports/plate_image_capture.dart';
import 'package:parking_management/features/settings/application/branding_cubit.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'fake_parking_backend.dart';
import 'fake_supabase_client.dart';

const operatorAna = Staff.operator(1, 'ana');
const adminLuis = Staff.admin(2, 'luis');

/// Boots the real composition root on a temporary directory. Only the network
/// edge ([FakeSupabaseClient], realtime), connectivity, the camera and the
/// platform keyring are replaced.
class WorkflowHarness {
  WorkflowHarness._(this._tester, this._directory);

  static bool _processReady = false;

  final WidgetTester _tester;
  final Directory _directory;
  final backend = FakeParkingBackend();
  final _connectivity = _SwitchableConnectivity();
  final _activity = _BackgroundActivity();
  late final server = FakeSupabaseClient(backend, const [
    operatorAna,
    adminLuis,
  ]);

  static Future<WorkflowHarness> start(WidgetTester tester) async {
    await _prepareProcess();
    final directory = await Directory.systemTemp.createTemp('parking_flow_');
    final harness = WorkflowHarness._(tester, directory);
    FlutterSecureStorage.setMockInitialValues({});
    PathProviderPlatform.instance = _TemporaryPaths(directory.path);
    await harness._boot();
    return harness;
  }

  static Future<void> _prepareProcess() async {
    if (_processReady) {
      return;
    }
    await initializeDateFormatting(formatLocale);
    Hive.registerAdapters();
    _processReady = true;
  }

  Future<void> _boot() async {
    await configureDependencies(
      BootOverrides(
        config: const AppConfig(
          appName: 'Parking Management',
          supabaseUrl: FakeSupabaseClient.url,
          supabaseAnonKey: 'anon',
        ),
        httpClient: server,
        realtimeTransport: (url, _) =>
            throw SocketException('realtime is not part of these flows: $url'),
      ),
    );
    server.onRequest = _activity.touch;
    configureHiveVault(_TrackedVault(_activity));
    serviceLocator
      ..allowReassignment = true
      ..registerSingleton<ConnectivityService>(_connectivity)
      ..registerSingleton<PlateImageCapture>(const _NoCamera());
    await serviceLocator<LocaleCubit>().select(defaultLocale);
    await serviceLocator<AuthCubit>().restore();
    await _pumpApp();
  }

  /// Same order as `main()`: session first, then the outbox drain.
  Future<void> _pumpApp() async {
    serviceLocator<SyncService>().start();
    unawaited(serviceLocator<SyncStatusCubit>().load());
    unawaited(serviceLocator<ConnectivityCubit>().start());
    await _tester.pumpWidget(
      ParkingApp(
        authCubit: serviceLocator<AuthCubit>(),
        syncStatusCubit: serviceLocator<SyncStatusCubit>(),
        brandingCubit: serviceLocator<BrandingCubit>(),
        roleCubit: serviceLocator<EffectiveRoleCubit>(),
        connectivityCubit: serviceLocator<ConnectivityCubit>(),
        lotsCubit: serviceLocator<LotsCubit>(),
        themeCubit: serviceLocator<ThemeCubit>(),
        localeCubit: serviceLocator<LocaleCubit>(),
        autoLockCubit: serviceLocator<AutoLockCubit>(),
      ),
    );
  }

  /// Writes the server applied, in order (replays excluded).
  List<String> get committedRpcs => [
    for (final write in backend.committed) write.rpc,
  ];

  /// Requests fail and the device reports no interface.
  void goOffline() {
    server.reachable = false;
    _connectivity.report(online: false);
  }

  void goOnline() {
    server.reachable = true;
    _connectivity.report(online: true);
  }

  /// Waits for the background reads and the Hive caches they write.
  Future<void> settle() async {
    while (!_activity.hasSettled) {
      await _tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// The app is closed and opened again: only what is on disk is left.
  Future<void> restart() async {
    await _shutDown();
    await _boot();
  }

  /// Settles first, so nothing is written after the boxes are closed.
  Future<void> _shutDown() async {
    await settle();
    await _tester.pumpWidget(const SizedBox.shrink());
    await serviceLocator<SyncService>().dispose();
    await Supabase.instance.dispose();
    await serviceLocator.reset();
    await Hive.close();
    resetHiveVault();
  }

  Future<void> stop() async {
    await _shutDown();
    await _connectivity.close();
    await _directory.delete(recursive: true);
    expect(server.unhandled, isEmpty, reason: 'requests the fake ignores');
  }
}

/// Requests and the boxes opened to cache their answers. A box still opening
/// counts as work however long the disk takes; `Hive.close` waits for writes.
class _BackgroundActivity {
  final _sinceLast = Stopwatch()..start();
  int _opening = 0;

  bool get hasSettled => _opening == 0 && _sinceLast.elapsedMilliseconds > 200;

  void touch() => _sinceLast.reset();

  Future<T> track<T>(Future<T> Function() open) async {
    _opening++;
    try {
      return await open();
    } finally {
      _opening--;
      touch();
    }
  }
}

/// The production vault, observed.
class _TrackedVault extends HiveVault {
  _TrackedVault(this._activity)
    : super(SecureStorageHiveKeyProvider(PlatformSecretStore()));

  final _BackgroundActivity _activity;

  @override
  Future<Box<T>> open<T>(String name) =>
      _activity.track(() => super.open<T>(name));
}

class _SwitchableConnectivity implements ConnectivityService {
  final _changes = StreamController<bool>.broadcast();
  bool _online = true;

  void report({required bool online}) {
    _online = online;
    _changes.add(online);
  }

  Future<void> close() => _changes.close();

  @override
  Future<bool> isOnline() async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _changes.stream;
}

class _NoCamera implements PlateImageCapture {
  const _NoCamera();

  @override
  Future<XFile?> capture() async => null;
}

class _TemporaryPaths extends PathProviderPlatform {
  _TemporaryPaths(this._root);

  final String _root;

  @override
  Future<String?> getApplicationDocumentsPath() async => _root;

  @override
  Future<String?> getApplicationSupportPath() async => _root;

  @override
  Future<String?> getApplicationCachePath() async => _root;

  @override
  Future<String?> getTemporaryPath() async => _root;
}
