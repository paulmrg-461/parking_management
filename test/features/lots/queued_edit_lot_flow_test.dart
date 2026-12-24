import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:parking_management/app/di/hive_registrar.g.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/core/network/connectivity_service.dart';
import 'package:parking_management/core/storage/hive_encryption.dart';
import 'package:parking_management/core/sync/conflict/conflict_resolution.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/sync_service.dart';
import 'package:parking_management/core/sync/user_scoped_sync_outbox.dart';
import 'package:parking_management/features/categories/domain/entities/category.dart';
import 'package:parking_management/features/categories/infrastructure/category_local_data_source.dart';
import 'package:parking_management/features/categories/infrastructure/category_mutation_replayer.dart';
import 'package:parking_management/features/categories/infrastructure/category_remote_data_source.dart';
import 'package:parking_management/features/categories/infrastructure/category_repository_impl.dart';
import 'package:parking_management/features/tariffs/domain/commands/update_tariff_command.dart';
import 'package:parking_management/features/tariffs/domain/entities/tariff.dart';
import 'package:parking_management/features/tariffs/infrastructure/tariff_local_data_source.dart';
import 'package:parking_management/features/tariffs/infrastructure/tariff_mutation_replayer.dart';
import 'package:parking_management/features/tariffs/infrastructure/tariff_remote_data_source.dart';
import 'package:parking_management/features/tariffs/infrastructure/tariff_repository_impl.dart';
import 'package:parking_management/features/vehicles/domain/commands/update_vehicle_command.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';
import 'package:parking_management/features/vehicles/infrastructure/vehicle_local_data_source.dart';
import 'package:parking_management/features/vehicles/infrastructure/vehicle_mutation_replayer.dart';
import 'package:parking_management/features/vehicles/infrastructure/vehicle_remote_data_source.dart';
import 'package:parking_management/features/vehicles/infrastructure/vehicle_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide LocalStorage;

import '../../helpers/fake_sync_outbox.dart';

class _Connectivity implements ConnectivityService {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onConnectivityChanged => const Stream<bool>.empty();
}

typedef _Row = Map<String, dynamic>;

/// PostgREST with the lot policies: a request sees only the rows of its
/// `x-lot-id`, and a policy that meets a row for a lot the user does not belong
/// to raises `LotRequiredError` (see queued_edit_lot_test.sql).
class _Server {
  final Map<String, List<_Row>> tables = {
    'categories': [
      {'id': 1, 'lot_id': 1, 'name': 'car', 'capacity': 5, 'version': 1},
      {'id': 2, 'lot_id': 2, 'name': 'bus', 'capacity': 9, 'version': 3},
    ],
    'tariffs': [
      {
        'id': 20,
        'lot_id': 2,
        'category_id': 2,
        'type': 'hourly',
        'amount': 3000,
        'active': true,
        'version': 4,
      },
    ],
    // `lot_id` stands for the lot that served the vehicle; it is not a column.
    'vehicles': [
      {
        'id': 30,
        'lot_id': 2,
        'plate': 'ABC123',
        'category_id': 2,
        'color': 'red',
        'brand': 'Kia',
        'version': 6,
      },
    ],
  };
  Set<int> memberOf = {1, 2};
  bool online = true;
  final List<http.Request> writes = [];

  _Row row(String table, int id) =>
      tables[table]!.firstWhere((row) => row['id'] == id);

  bool has(String table, int id) =>
      tables[table]!.any((row) => row['id'] == id);

  Future<http.Response> handle(http.Request request) async {
    if (!online) {
      throw http.ClientException('offline');
    }
    if (request.method != 'GET') {
      writes.add(request);
    }
    final lot = int.parse(request.headers['x-lot-id']!);
    final target = request.url.pathSegments.last;
    return target == 'update_vehicle_details'
        ? _updateVehicle(request, lot)
        : _table(request, target, lot);
  }

  http.Response _table(http.Request request, String table, int lot) {
    final query = request.url.queryParameters;
    final matching = [
      for (final row in tables[table]!)
        if (_matches(row, query, 'id') && _matches(row, query, 'version')) row,
    ];
    if (matching.isNotEmpty && !memberOf.contains(lot)) {
      return _error(request, 'LotRequiredError');
    }
    final visible = [
      for (final row in matching)
        if (row['lot_id'] == lot) row,
    ];
    if (request.method == 'DELETE') {
      tables[table]!.removeWhere(visible.contains);
    }
    if (request.method == 'PATCH') {
      for (final row in visible) {
        row
          ..addAll(jsonDecode(request.body) as _Row)
          ..['version'] = (row['version'] as int) + 1;
      }
    }
    return _json(request, [for (final row in visible) _public(table, row)]);
  }

  http.Response _updateVehicle(http.Request request, int lot) {
    final body = jsonDecode(request.body) as _Row;
    final row = this.row('vehicles', body['p_id'] as int);
    if (!memberOf.contains(lot)) {
      return _error(request, 'LotRequiredError');
    }
    if (row['lot_id'] != lot) {
      return _error(request, 'VehicleNotFoundError');
    }
    if (body['p_base_version'] != null &&
        body['p_base_version'] != row['version']) {
      return _error(request, 'VersionConflictError');
    }
    row
      ..addAll(body['p_patch'] as _Row)
      ..['version'] = (row['version'] as int) + 1;
    return _json(request, _public('vehicles', row));
  }

  bool _matches(_Row row, Map<String, String> query, String column) =>
      query[column] == null || query[column] == 'eq.${row[column]}';

  _Row _public(String table, _Row row) =>
      table == 'vehicles' ? ({...row}..remove('lot_id')) : row;

  http.Response _error(http.Request request, String message) =>
      _json(request, {'code': 'P0001', 'message': message}, status: 400);

  http.Response _json(http.Request request, Object body, {int status = 200}) =>
      http.Response(
        jsonEncode(body),
        status,
        headers: {'content-type': 'application/json'},
        request: request,
      );
}

/// The real repositories, caches, replayers and queue rules on one device.
class _Device {
  _Device(this.server) {
    client = SupabaseClient(
      'http://localhost:8000',
      'anon',
      httpClient: MockClient(server.handle),
    );
    lots.onChanged = (lot) =>
        client.headers = {...client.headers, 'x-lot-id': '$lot'};
    final categoryRemote = SupabaseCategoryRemoteDataSource(client, lots);
    final tariffRemote = SupabaseTariffRemoteDataSource(client);
    final vehicleRemote = SupabaseVehicleRemoteDataSource(client);
    categoryCache = HiveCategoryLocalDataSource(lots);
    tariffCache = HiveTariffLocalDataSource(lots);
    vehicleCache = HiveVehicleLocalDataSource(lots);
    categories = CategoryRepositoryImpl(
      categoryRemote,
      categoryCache,
      outbox,
      lots,
    );
    tariffs = TariffRepositoryImpl(tariffRemote, tariffCache, outbox, lots);
    vehicles = VehicleRepositoryImpl(vehicleRemote, vehicleCache, outbox, lots);
    sync = SyncService(outbox, _Connectivity(), [
      CategoryMutationReplayer(categoryRemote, categoryCache),
      TariffMutationReplayer(tariffRemote, tariffCache),
      VehicleMutationReplayer(vehicleRemote, vehicleCache),
    ]);
  }

  final _Server server;
  final LotSession lots = LotSession();
  final FakeSyncOutbox queue = FakeSyncOutbox();
  String? user = 'ana';
  late final UserScopedSyncOutbox outbox = UserScopedSyncOutbox(
    queue,
    () async => user,
  );
  late final SupabaseClient client;
  late final CategoryLocalDataSource categoryCache;
  late final TariffLocalDataSource tariffCache;
  late final VehicleLocalDataSource vehicleCache;
  late final CategoryRepositoryImpl categories;
  late final TariffRepositoryImpl tariffs;
  late final VehicleRepositoryImpl vehicles;
  late final SyncService sync;

  /// Opens lot 2, makes [edit] without network and comes back in lot 1.
  Future<void> offlineInLot2(Future<void> Function() edit) async {
    lots.select(2);
    await categories.list();
    await tariffs.list();
    await vehicleCache.upsert(
      const Vehicle(
        id: 30,
        plate: 'ABC123',
        categoryId: 2,
        color: 'red',
        brand: 'Kia',
        version: 6,
      ),
    );
    server.online = false;
    await edit();
    server
      ..online = true
      ..writes.clear();
    lots.select(1);
    await categories.list();
  }
}

/// The entry as an app from before the lot was recorded wrote it.
PendingMutation _legacy(PendingMutation mutation) =>
    PendingMutation.fromJson({...mutation.toJson()}..remove('lotId'));

void main() {
  late Directory dir;
  late _Server server;
  late _Device device;

  setUpAll(() => Hive.registerAdapters());

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('queued_edit_lot');
    Hive.init(dir.path);
    server = _Server();
    device = _Device(server);
  });

  tearDown(() async {
    await device.sync.dispose();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  group('after a lot switch', () {
    test('Success: a category edit lands in its lot and its cache', () async {
      await device.offlineInLot2(
        () => device.categories.setCapacity(2, 12, baseVersion: 3),
      );

      await device.sync.flush();

      expect(device.queue.all, isEmpty);
      expect(server.row('categories', 2)['capacity'], 12);
      expect(server.writes.single.headers['x-lot-id'], '2');
      expect(
        [for (final row in await device.categoryCache.readAll()) row.id],
        [1],
        reason: 'the active lot must not show a category of the other',
      );
      device.lots.select(2);
      expect((await device.categoryCache.readAll()).single.version, 4);
    });

    test('Success: a category delete is not lost', () async {
      await device.offlineInLot2(() => device.categories.delete(2));

      await device.sync.flush();

      expect(device.queue.all, isEmpty);
      expect(server.has('categories', 2), isFalse);
    });

    test('Success: a tariff edit and a tariff delete land in order', () async {
      await device.offlineInLot2(() async {
        await device.tariffs.update(
          const UpdateTariffCommand(id: 20, amount: 4500),
        );
      });
      await device.sync.flush();
      expect(server.row('tariffs', 20)['amount'], 4500);
      expect(await device.tariffCache.readAll(), isEmpty);

      await device.offlineInLot2(() => device.tariffs.delete(20));
      await device.sync.flush();
      expect(server.has('tariffs', 20), isFalse);
      expect(device.queue.all, isEmpty);
    });

    test('Success: a vehicle edit goes to the RPC of its lot', () async {
      await device.offlineInLot2(
        () => device.vehicles.update(
          const UpdateVehicleCommand(id: 30, color: 'blue'),
        ),
      );

      await device.sync.flush();

      expect(device.queue.all, isEmpty);
      expect(server.row('vehicles', 30)['color'], 'blue');
      expect(jsonDecode(server.writes.single.body)['p_patch'], {
        'color': 'blue',
      });
      expect(await device.vehicleCache.readAll(), isEmpty);
      device.lots.select(2);
      expect((await device.vehicleCache.readAll()).single.color, 'blue');
    });

    test('Success: two edits of one row replay in order, one lot', () async {
      await device.offlineInLot2(() async {
        await device.categories.setCapacity(2, 12);
        await device.categories.update(2, 'coach');
      });

      // The second edit started from the version before the first one: it is
      // merged on the row of its lot and sent by the next pass.
      await device.sync.flush();
      await device.sync.flush();

      expect(device.queue.all, isEmpty);
      expect(server.row('categories', 2), containsPair('name', 'coach'));
      expect(server.row('categories', 2), containsPair('capacity', 12));
      expect(
        {for (final write in server.writes) write.headers['x-lot-id']},
        {'2'},
      );
    });

    test('Security: a switch during the request keeps the lot', () async {
      device.lots.select(2);
      await device.categories.list();
      server.online = false;
      final edit = device.categories.setCapacity(2, 12);
      device.lots.select(1);
      await edit;

      expect(device.queue.all.single.toJson()['lotId'], 2);
    });
  });

  group('conflicts', () {
    test('Success: keep mine re-sends to the lot of the entry', () async {
      await device.offlineInLot2(() => device.categories.setCapacity(2, 12));
      server.row('categories', 2).addAll({'capacity': 20, 'version': 5});
      await device.sync.flush();

      final parked = (await device.outbox.listConflicts()).single;
      expect(parked.value.conflictKind, 'edited');
      expect(parked.value.decodeServerRow()!['capacity'], 20);

      await device.sync.resolve(parked.key, const KeepMine());
      await device.sync.flush();

      expect(server.row('categories', 2)['capacity'], 12);
      expect(device.queue.all, isEmpty);
    });

    test('Success: take the server fills the cache of the lot', () async {
      await device.offlineInLot2(() => device.categories.setCapacity(2, 12));
      server.row('categories', 2).addAll({'capacity': 20, 'version': 5});
      await device.sync.flush();
      final parked = (await device.outbox.listConflicts()).single;

      await device.sync.resolve(parked.key, const KeepTheirs());

      expect(
        [for (final row in await device.categoryCache.readAll()) row.id],
        [1],
      );
      device.lots.select(2);
      expect((await device.categoryCache.readAll()).single.capacity, 20);
    });

    test(
      'Success: a stale vehicle edit shows the row of its lot, not a deletion',
      () async {
        await device.offlineInLot2(
          () => device.vehicles.update(
            const UpdateVehicleCommand(id: 30, color: 'blue'),
          ),
        );
        server.row('vehicles', 30).addAll({'color': 'green', 'version': 7});
        await device.sync.flush();

        final parked = (await device.outbox.listConflicts()).single;
        expect(parked.value.conflictKind, 'edited');
        await device.sync.resolve(parked.key, const KeepMine());
        await device.sync.flush();

        expect(server.row('vehicles', 30)['color'], 'blue');
        expect(device.queue.all, isEmpty);
      },
    );

    test('Success: accepting a deletion clears the cache of the lot', () async {
      await device.offlineInLot2(() => device.categories.setCapacity(2, 12));
      server.tables['categories']!.removeWhere((row) => row['id'] == 2);
      await device.sync.flush();
      final parked = (await device.outbox.listConflicts()).single;
      expect(parked.value.conflictKind, 'deleted');

      await device.sync.resolve(parked.key, const AcceptDeletion());

      device.lots.select(2);
      expect(await device.categoryCache.readAll(), isEmpty);
    });
  });

  group('a delete that matches no row', () {
    test('Success: a row already gone from its lot is settled', () async {
      await device.offlineInLot2(() => device.categories.delete(2));
      server.tables['categories']!.removeWhere((row) => row['id'] == 2);

      await device.sync.flush();

      expect(device.queue.all, isEmpty);
    });

    test('Security: a lot the user lost keeps the entry, parked', () async {
      await device.offlineInLot2(() => device.categories.delete(2));
      server.memberOf = {1};

      await device.sync.flush();

      expect(server.has('categories', 2), isTrue);
      final parked = (await device.outbox.listDeadLetters()).single.value;
      expect(parked.lastError, 'LotRequiredError');
    });

    test('Failure: an entry without a lot is parked, then works from the '
        'right lot', () async {
      await device.offlineInLot2(() => device.categories.delete(2));
      final entry = (await device.outbox.listPending()).single;
      await device.queue.replace(entry.key, _legacy(entry.value));

      await device.sync.flush();

      expect(server.has('categories', 2), isTrue);
      final parked = (await device.outbox.listDeadLetters()).single;
      expect(parked.value.lastError, 'DeleteUnconfirmedError');

      device.lots.select(2);
      await device.sync.retry(parked.key);

      expect(server.has('categories', 2), isFalse);
      expect(device.queue.all, isEmpty);
    });

    test('Success: an entry without a lot made in the active one works as '
        'before', () async {
      await device.offlineInLot2(() => device.categories.delete(2));
      final entry = (await device.outbox.listPending()).single;
      await device.queue.replace(entry.key, _legacy(entry.value));
      device.lots.select(2);

      await device.sync.flush();

      expect(server.has('categories', 2), isFalse);
      expect(device.queue.all, isEmpty);
    });
  });

  group('users', () {
    test('Security: an edit of one user never replays as another', () async {
      await device.offlineInLot2(
        () => device.vehicles.update(
          const UpdateVehicleCommand(id: 30, color: 'blue'),
        ),
      );
      expect(device.queue.all.single.userKey, 'ana');

      device.user = 'beto';
      await device.sync.flush();
      expect(server.writes, isEmpty);
      expect(device.queue.all, hasLength(1));

      // Back in, with whatever lot the session restores.
      device.user = 'ana';
      await device.sync.flush();
      expect(server.row('vehicles', 30)['color'], 'blue');
    });

    test('Security: a conflict solved by another user waits for its owner '
        'and keeps its lot', () async {
      await device.offlineInLot2(() => device.categories.setCapacity(2, 12));
      server.row('categories', 2).addAll({'capacity': 20, 'version': 5});
      await device.sync.flush();
      final parked = (await device.outbox.listConflicts()).single;

      device.user = 'beto';
      await device.sync.resolve(parked.key, const KeepMine());
      await device.sync.flush();
      expect(server.row('categories', 2)['capacity'], 20);

      device.user = 'ana';
      await device.sync.flush();
      expect(server.row('categories', 2)['capacity'], 12);
    });
  });

  test('Security: the caches of two lots never mix', () async {
    device.lots.select(1);
    await device.categoryCache.upsert(
      const Category(id: 7, name: 'x'),
      lotId: 2,
    );
    await device.tariffCache.upsert(
      const Tariff(id: 7, categoryId: 1, type: TariffType.hourly, amount: 1),
      lotId: 2,
    );
    await device.vehicleCache.upsert(
      const Vehicle(id: 7, plate: 'X', categoryId: 1),
      lotId: 2,
    );

    expect(await device.categoryCache.readAll(), isEmpty);
    expect(await device.tariffCache.readAll(), isEmpty);
    expect(await device.vehicleCache.readAll(), isEmpty);
  });

  test('Success: vehicles cached by an older build stay readable', () async {
    const old = Vehicle(id: 7, plate: 'OLD', categoryId: 1);
    final box = await openEncryptedBox<Vehicle>('vehicles');
    await box.put(7, old);
    device.lots.select(2);
    expect(await device.vehicleCache.readAll(), [old]);

    const fresh = Vehicle(id: 7, plate: 'NEW', categoryId: 1);
    await device.vehicleCache.upsert(fresh);
    expect(await device.vehicleCache.readAll(), [fresh]);

    await box.put(8, old);
    await device.vehicleCache.cacheAll(const [fresh]);
    expect(await device.vehicleCache.readAll(), [fresh]);
  });
}
