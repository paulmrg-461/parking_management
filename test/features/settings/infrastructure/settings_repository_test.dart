import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:parking_management/app/di/hive_registrar.g.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/sync/conflict/three_way_merge.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/settings/domain/entities/region_status.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_local_data_source.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_mutation_replayer.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_remote_data_source.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_repository_impl.dart';

import '../../../helpers/fake_sync_outbox.dart';

const _remoteSettings = ParkingSettings(
  name: 'Parqueadero Central',
  address: 'Cra 7 # 12-34',
  phone: '+57 300 111 2233',
  logoVersion: 1,
  version: 3,
);

const _logo = [1, 2, 3, 4];

class _FakeRemote implements ParkingSettingsRemoteDataSource {
  _FakeRemote({this.failWithNetwork = false});

  final bool failWithNetwork;
  ParkingSettings settings = _remoteSettings;
  Map<String, dynamic>? lastPatch;
  int? lastPatchLot;
  int? lastPatchVersion;
  VersionConflictFailure? conflict;
  Uint8List? uploaded;

  void _ensureOnline() {
    if (failWithNetwork) {
      throw const NetworkFailure('offline');
    }
  }

  @override
  Future<ParkingSettings> fetch() async {
    _ensureOnline();
    return settings;
  }

  @override
  Future<ParkingSettings> patch(
    Map<String, dynamic> fields, {
    int? lotId,
    int? baseVersion,
  }) async {
    lastPatchVersion = baseVersion;
    final error = conflict;
    if (error != null) {
      throw error;
    }
    _ensureOnline();
    lastPatch = fields;
    lastPatchLot = lotId;
    settings = settings.copyWith(
      name: fields['name'] as String? ?? settings.name,
      address: fields['address'] as String? ?? settings.address,
      schedule: fields['schedule'] as String? ?? settings.schedule,
      phone: fields['phone'] as String? ?? settings.phone,
      website: fields['website'] as String? ?? settings.website,
      whatsapp: fields['whatsapp'] as String? ?? settings.whatsapp,
      policePhone: fields['police_phone'] as String? ?? settings.policePhone,
      evidenceRetentionDays:
          fields['evidence_retention_days'] as int? ??
          settings.evidenceRetentionDays,
    );
    return settings;
  }

  @override
  Future<ParkingSettings> uploadCover(Uint8List bytes) async {
    _ensureOnline();
    uploaded = bytes;
    settings = settings.copyWith(coverPath: 'cover_1', coverVersion: 1);
    return settings;
  }

  @override
  Future<ParkingSettings> uploadLogo(Uint8List bytes) async {
    _ensureOnline();
    uploaded = bytes;
    settings = settings.copyWith(logoVersion: settings.logoVersion + 1);
    return settings;
  }

  @override
  Future<Uint8List> fetchLogo() async {
    _ensureOnline();
    return Uint8List.fromList(_logo);
  }

  @override
  Future<String> resetLegalPolicy() async {
    _ensureOnline();
    return 'POLITICAS {{parking}}';
  }

  @override
  Future<RegionStatus> regionStatus() async {
    _ensureOnline();
    return const RegionStatus(
      country: 'CO',
      currency: 'COP',
      currencyLocked: true,
      lockReasons: ['tariffs'],
    );
  }
}

void main() {
  late Directory tempDir;
  late FakeSyncOutbox outbox;

  setUpAll(() {
    Hive.registerAdapters();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('settings_repo_test');
    Hive.init(tempDir.path);
    outbox = FakeSyncOutbox();
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  ParkingSettingsRepositoryImpl repository(_FakeRemote remote) =>
      ParkingSettingsRepositoryImpl(
        remote,
        HiveParkingSettingsLocalDataSource(LotSession()),
        outbox,
        LotSession(),
      );

  test('Success: load fetches remote settings and caches them', () async {
    final repo = repository(_FakeRemote());

    final loaded = await repo.load();

    expect(loaded.name, 'Parqueadero Central');
    expect((await repo.loadCached())?.name, 'Parqueadero Central');
  });

  test('Success: save online hits the backend and updates the cache', () async {
    final remote = _FakeRemote();
    final repo = repository(remote);
    const edited = ParkingSettings(
      name: 'Parqueadero Sur',
      address: 'Cll 1 # 2-3',
    );

    final saved = await repo.save(edited);

    expect(saved.name, 'Parqueadero Sur');
    expect(remote.lastPatch?['name'], 'Parqueadero Sur');
    expect((await repo.loadCached())?.name, 'Parqueadero Sur');
    expect(outbox.enqueued, isEmpty);
  });

  test('Success: the police quadrant is part of the saved payload', () async {
    final remote = _FakeRemote();
    final repo = repository(remote);

    final saved = await repo.save(
      const ParkingSettings(
        name: 'Parqueadero Sur',
        policePhone: '+57 300 111 2233',
      ),
    );

    expect(remote.lastPatch?['police_phone'], '+57 300 111 2233');
    expect(saved.policePhone, '+57 300 111 2233');
  });

  test(
    'Failure: offline load falls back to the cache and then to defaults',
    () async {
      final local = HiveParkingSettingsLocalDataSource(LotSession());
      await ParkingSettingsRepositoryImpl(
        _FakeRemote(),
        local,
        outbox,
        LotSession(),
      ).load();

      final offline = ParkingSettingsRepositoryImpl(
        _FakeRemote(failWithNetwork: true),
        local,
        outbox,
        LotSession(),
      );
      final fromCache = await offline.load();

      // Emptied cache: the caller still gets usable defaults, no error.
      final box = await Hive.openBox<ParkingSettings>('parking_settings');
      await box.clear();
      final defaults = await offline.load();

      expect(fromCache.name, 'Parqueadero Central');
      expect(defaults, ParkingSettings.defaults());
    },
  );

  test(
    'Failure: offline save applies optimistically and enqueues a mutation',
    () async {
      final local = HiveParkingSettingsLocalDataSource(LotSession());
      await ParkingSettingsRepositoryImpl(
        _FakeRemote(),
        local,
        outbox,
        LotSession(),
      ).load();
      final offline = ParkingSettingsRepositoryImpl(
        _FakeRemote(failWithNetwork: true),
        local,
        outbox,
        LotSession(),
      );

      final result = await offline.save(
        const ParkingSettings(
          name: 'Parqueadero Central',
          address: 'Cra 7 # 12-34',
          phone: '+57 300 111 2233',
          logoVersion: 1,
        ).copyWith(name: 'Parqueadero Norte'),
      );

      expect(result.name, 'Parqueadero Norte');
      expect((await offline.loadCached())?.name, 'Parqueadero Norte');
      expect(outbox.enqueued, hasLength(1));
      final mutation = outbox.enqueued.single;
      expect(mutation.entityType, MutationEntity.settings);
      expect(mutation.operation, MutationOperation.update);
      expect(mutation.entityId, isNull);
      expect(mutation.decodePayload()['name'], 'Parqueadero Norte');
    },
  );

  test(
    'Failure: offline logo upload throws and leaves the cache untouched',
    () async {
      final local = HiveParkingSettingsLocalDataSource(LotSession());
      final online = ParkingSettingsRepositoryImpl(
        _FakeRemote(),
        local,
        outbox,
        LotSession(),
      );
      await online.load();
      await online.uploadLogo(Uint8List.fromList(_logo));
      final cachedVersion = (await online.loadCached())!.logoVersion;

      final offline = ParkingSettingsRepositoryImpl(
        _FakeRemote(failWithNetwork: true),
        local,
        outbox,
        LotSession(),
      );

      await expectLater(
        offline.uploadLogo(Uint8List.fromList(const [9, 9, 9])),
        throwsA(isA<NetworkFailure>()),
      );
      expect((await offline.loadCached())?.logoVersion, cachedVersion);
      expect(await offline.loadLogo(cachedVersion), Uint8List.fromList(_logo));
      expect(outbox.enqueued, isEmpty);
    },
  );

  test('Security: the settings cache never leaks across lots', () async {
    final session = LotSession()..select(1);
    final local = HiveParkingSettingsLocalDataSource(session);

    await local.upsert(const ParkingSettings(name: 'Lot One'));
    expect((await local.read())?.name, 'Lot One');

    session.select(2);
    expect(await local.read(), isNull);

    await local.upsert(const ParkingSettings(name: 'Lot Two'));
    expect((await local.read())?.name, 'Lot Two');

    session.select(1);
    expect((await local.read())?.name, 'Lot One');
  });

  test('Security: logo bytes are keyed by lot and version', () async {
    final session = LotSession()..select(1);
    final local = HiveParkingSettingsLocalDataSource(session);
    final bytes = Uint8List.fromList([1, 2, 3]);

    await local.putLogo(1, bytes);
    expect(await local.readLogo(1), bytes);

    session.select(2);
    expect(await local.readLogo(1), isNull);
  });

  test('Security: each lot stores its logo under its own object', () {
    expect(logoPathForLot(1), 'logo_1');
    expect(logoPathForLot(2), 'logo_2');
    expect(logoPathForLot(1), isNot(logoPathForLot(2)));
  });

  test('Success: evidence retention round-trips through the payload', () async {
    final repo = ParkingSettingsRepositoryImpl(
      _FakeRemote(),
      HiveParkingSettingsLocalDataSource(LotSession()),
      outbox,
      LotSession(),
    );

    final saved = await repo.save(
      const ParkingSettings(
        name: 'Parqueadero Central',
        evidenceRetentionDays: 90,
      ),
    );

    expect(saved.evidenceRetentionDays, 90);
    expect((await repo.loadCached())?.evidenceRetentionDays, 90);
  });

  group('offline edits replay into the lot they were made for', () {
    test(
      'Success: an offline save records the active lot in the payload',
      () async {
        final session = LotSession()..select(3);
        final repo = ParkingSettingsRepositoryImpl(
          _FakeRemote(failWithNetwork: true),
          HiveParkingSettingsLocalDataSource(session),
          outbox,
          session,
        );

        await repo.save(const ParkingSettings(name: 'Lot Three'));

        expect(outbox.enqueued.single.decodePayload()['lot_id'], 3);
      },
    );

    test(
      'Security: a replay after a lot switch patches the original lot only',
      () async {
        final session = LotSession()..select(2);
        final local = HiveParkingSettingsLocalDataSource(session);
        await local.upsert(const ParkingSettings(name: 'Lot Two'));
        final remote = _FakeRemote();

        final version = await ParkingSettingsMutationReplayer(
          remote,
          local,
        ).replay(_settingsMutation('{"name":"Lot One edited","lot_id":1}'));

        expect(version, remote.settings.version);
        expect(remote.lastPatchLot, 1);
        expect(remote.lastPatch, isNot(contains('lot_id')));
        expect((await local.read())?.name, 'Lot Two');
        session.select(1);
        expect((await local.read())?.name, 'Lot One edited');
      },
    );

    test(
      'Failure: a legacy payload without lot_id falls back to the active lot',
      () async {
        final remote = _FakeRemote();

        await ParkingSettingsMutationReplayer(
          remote,
          HiveParkingSettingsLocalDataSource(LotSession()..select(2)),
        ).replay(_settingsMutation('{"name":"Legacy"}'));

        expect(remote.lastPatchLot, isNull);
        expect(remote.lastPatch?['name'], 'Legacy');
      },
    );
  });

  test(
    'Security: a save never takes back the change of another admin',
    () async {
      final remote = _FakeRemote();
      final repo = repository(remote);
      final seeded = await repo.load();
      // Another admin saves; a refresh of the branding caches the new row.
      remote.settings = const ParkingSettings(
        name: 'Parqueadero Central',
        address: 'Moved to Calle 100',
        phone: '+57 300 111 2233',
        logoVersion: 1,
        version: 4,
      );
      await repo.load();

      await repo.save(seeded.copyWith(name: 'Parqueadero Sur'), base: seeded);

      expect(remote.lastPatch, {'name': 'Parqueadero Sur'});
      expect(
        remote.lastPatchVersion,
        3,
        reason: 'the server detects the clash',
      );
    },
  );

  test('Security: a late answer is cached for the lot that asked', () async {
    final session = LotSession()..select(1);
    final local = HiveParkingSettingsLocalDataSource(session);
    final remote = _SlowRemote();
    final repo = ParkingSettingsRepositoryImpl(remote, local, outbox, session);

    final loading = repo.load();
    session.select(2);
    remote.answer.complete(const ParkingSettings(name: 'Lot One'));
    await loading;

    expect(await local.read(), isNull);
    session.select(1);
    expect((await local.read())?.name, 'Lot One');
  });

  test('Success: a conflict in one lot does not lock the others', () async {
    final session = LotSession()..select(2);
    await outbox.enqueue(
      _settingsMutation('{"name":"X","lot_id":1}')
          .asConflict(kind: 'edited', serverRow: const {'version': 4}),
    );
    final remote = _FakeRemote();
    final repo = ParkingSettingsRepositoryImpl(
      remote,
      HiveParkingSettingsLocalDataSource(session),
      outbox,
      session,
    );
    final loaded = await repo.load();

    await repo.save(loaded.copyWith(name: 'Lot Two'));

    expect(remote.lastPatch, {'name': 'Lot Two'});
  });

  test('Success: saving with no changes sends nothing', () async {
    final remote = _FakeRemote();
    final repo = repository(remote);
    final loaded = await repo.load();

    final saved = await repo.save(loaded);

    expect(remote.lastPatch, isNull);
    expect(saved.name, loaded.name);
    expect(outbox.enqueued, isEmpty);
  });

  test('Success: an edit sends the base version and only the diff', () async {
    final remote = _FakeRemote();
    final repo = repository(remote);
    final loaded = await repo.load();

    await repo.save(loaded.copyWith(name: 'Parqueadero Sur'));

    expect(remote.lastPatch, {'name': 'Parqueadero Sur'});
    expect(loaded.version, 3);
    expect(remote.lastPatchVersion, 3);
  });

  test('Failure: an online conflict is parked with the server row', () async {
    await repository(_FakeRemote()).load();
    final remote = _FakeRemote()
      ..conflict = VersionConflictFailure({
        'name': 'Otra sede',
        'logo_version': 4,
        'version': 9,
      });
    final repo = repository(remote);
    await repo.load();

    await expectLater(
      repo.save((await repo.loadCached())!.copyWith(name: 'Parqueadero Sur')),
      throwsA(isA<VersionConflictFailure>()),
    );

    final parked = (await outbox.listConflicts()).single;
    expect(parked.value.decodePayload()['name'], 'Parqueadero Sur');
    expect(parked.value.decodeServerRow()?['version'], 9);
  });

  test('Security: a pending conflict blocks further edits', () async {
    await outbox.enqueue(
      PendingMutation(
        entityType: MutationEntity.settings,
        operation: MutationOperation.update,
        entityId: null,
        payloadJson: '{"name":"Parqueadero Sur"}',
        enqueuedAt: DateTime.utc(2026, 1, 1),
      ).asConflict(kind: 'edited', serverRow: {'version': 3}),
    );
    final remote = _FakeRemote();
    final repo = repository(remote);
    await repo.load();

    await expectLater(
      repo.save(const ParkingSettings(name: 'Otra')),
      throwsA(
        isA<ValidationFailure>().having(
          (failure) => failure.code,
          'code',
          ClientFailureCodes.conflictPending,
        ),
      ),
    );
    expect(remote.lastPatch, isNull);
  });

  test(
    'Success: an offline edit queues only the changed fields and the base',
    () async {
      final local = HiveParkingSettingsLocalDataSource(LotSession());
      final session = LotSession()..select(1);
      await ParkingSettingsRepositoryImpl(
        _FakeRemote(),
        local,
        outbox,
        session,
      ).load();
      final offline = ParkingSettingsRepositoryImpl(
        _FakeRemote(failWithNetwork: true),
        local,
        outbox,
        session,
      );
      final cached = (await offline.loadCached())!;

      await offline.save(cached.copyWith(name: 'Parqueadero Norte'));

      final queued = outbox.enqueued.single;
      expect(queued.decodePayload(), {
        'name': 'Parqueadero Norte',
        'lot_id': 1,
      });
      expect(cached.version, 3);
      expect(queued.baseVersion, 3);
      expect(queued.decodeBaseSnapshot()?['name'], cached.name);
    },
  );

  test(
    'Success: a text edit merges cleanly past a logo uploaded meanwhile',
    () async {
      final plan = planMerge(
        base: {'name': 'Central', 'logo_version': 1},
        mine: {'name': 'Central Norte'},
        theirs: {'name': 'Central', 'logo_version': 2},
      );

      expect(plan.conflicts, isEmpty);
      expect(plan.autoApply, {'name': 'Central Norte'});
    },
  );
}

PendingMutation _settingsMutation(String payload) => PendingMutation(
  entityType: MutationEntity.settings,
  operation: MutationOperation.update,
  entityId: null,
  payloadJson: payload,
  enqueuedAt: DateTime.utc(2026, 1, 1),
);

class _SlowRemote extends _FakeRemote {
  final answer = Completer<ParkingSettings>();

  @override
  Future<ParkingSettings> fetch() => answer.future;
}
