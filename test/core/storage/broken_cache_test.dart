import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart' show HiveError;
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/features/categories/domain/entities/category.dart';
import 'package:parking_management/features/categories/infrastructure/category_local_data_source.dart';
import 'package:parking_management/features/categories/infrastructure/category_mutation_replayer.dart';
import 'package:parking_management/features/categories/infrastructure/category_remote_data_source.dart';
import 'package:parking_management/features/categories/infrastructure/category_repository_impl.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_local_data_source.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_mutation_replayer.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_remote_data_source.dart';
import 'package:parking_management/features/settings/infrastructure/parking_settings_repository_impl.dart';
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

import '../../helpers/fake_sync_outbox.dart';

/// Every call fails, like a full disk or a damaged file.
mixin _Broken {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw HiveError('No space left on device');
}

class _Tariffs with _Broken implements TariffLocalDataSource {}

class _Categories with _Broken implements CategoryLocalDataSource {}

class _Vehicles with _Broken implements VehicleLocalDataSource {}

class _Settings with _Broken implements ParkingSettingsLocalDataSource {}

const _tariff = Tariff(
  id: 1,
  categoryId: 1,
  type: TariffType.hourly,
  amount: 3000,
);
const _category = Category(id: 1, name: 'Car');
const _vehicle = Vehicle(id: 1, plate: 'ABC123', categoryId: 1);
const _settings = ParkingSettings(name: 'Central', version: 2);

/// The network answers, or is down.
class _Api {
  _Api(this._answers, {this.online = true});

  final Map<Symbol, Object?> _answers;
  final bool online;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (!online) {
      throw const NetworkFailure('offline');
    }
    return switch (_answers[invocation.memberName]) {
      final List<Tariff> list => Future.value(list),
      final List<Category> list => Future.value(list),
      final List<Vehicle> list => Future.value(list),
      final Tariff row => Future.value(row),
      final Category row => Future.value(row),
      final Vehicle row => Future.value(row),
      final ParkingSettings row => Future.value(row),
      final other => throw StateError('no answer: $other'),
    };
  }
}

class _TariffApi extends _Api implements TariffRemoteDataSource {
  _TariffApi(super._answers, {super.online});
}

class _CategoryApi extends _Api implements CategoryRemoteDataSource {
  _CategoryApi(super._answers, {super.online});
}

class _VehicleApi extends _Api implements VehicleRemoteDataSource {
  _VehicleApi(super._answers, {super.online});
}

class _SettingsApi extends _Api implements ParkingSettingsRemoteDataSource {
  _SettingsApi(super._answers, {super.online});
}

void main() {
  final lots = LotSession()..select(1);
  final outbox = FakeSyncOutbox();

  group('a device that cannot keep copies still works', () {
    test('Success: tariffs are listed and saved', () async {
      final repository = TariffRepositoryImpl(
        _TariffApi({
          #list: [_tariff],
          #update: _tariff,
        }),
        _Tariffs(),
        outbox,
        lots,
      );

      expect(await repository.list(), [_tariff]);
      expect(
        await repository.update(const UpdateTariffCommand(id: 1, amount: 3000)),
        _tariff,
      );
    });

    test('Success: categories are listed and saved', () async {
      final repository = CategoryRepositoryImpl(
        _CategoryApi({
          #list: [_category],
          #patch: _category,
        }),
        _Categories(),
        outbox,
        lots,
      );

      expect(await repository.list(), [_category]);
      expect(await repository.update(1, 'Car'), _category);
    });

    test('Success: vehicles are listed and saved', () async {
      final repository = VehicleRepositoryImpl(
        _VehicleApi({
          #list: [_vehicle],
          #update: _vehicle,
        }),
        _Vehicles(),
        outbox,
        lots,
      );

      expect(await repository.list(), [_vehicle]);
      expect(
        await repository.update(
          const UpdateVehicleCommand(id: 1, color: 'Red'),
        ),
        _vehicle,
      );
    });

    test('Success: settings are loaded and saved', () async {
      final repository = ParkingSettingsRepositoryImpl(
        _SettingsApi({#fetch: _settings, #patch: _settings}),
        _Settings(),
        outbox,
        lots,
      );

      expect(await repository.loadCached(), isNull);
      expect(await repository.load(), _settings);
      expect(await repository.save(_settings), _settings);
    });
  });

  test('Security: a sent entry is not rejected for want of a copy', () async {
    PendingMutation queued(MutationEntity entity) => PendingMutation(
      entityType: entity,
      operation: MutationOperation.update,
      entityId: 1,
      payloadJson: '{}',
      enqueuedAt: DateTime.utc(2026),
      baseVersion: 1,
      lotId: 1,
    );
    final replayers = [
      TariffMutationReplayer(_TariffApi({#update: _tariff}), _Tariffs()),
      CategoryMutationReplayer(
        _CategoryApi({#patch: _category}),
        _Categories(),
      ),
      VehicleMutationReplayer(_VehicleApi({#update: _vehicle}), _Vehicles()),
      ParkingSettingsMutationReplayer(
        _SettingsApi({#patch: _settings}),
        _Settings(),
      ),
    ];

    for (final replayer in replayers) {
      await expectLater(replayer.replay(queued(replayer.entity)), completes);
    }
  });

  group('with no copy and no network', () {
    test('Failure: a list says there is no network, not "empty"', () async {
      for (final list in [
        TariffRepositoryImpl(
          _TariffApi(const {}, online: false),
          _Tariffs(),
          outbox,
          lots,
        ).list,
        CategoryRepositoryImpl(
          _CategoryApi(const {}, online: false),
          _Categories(),
          outbox,
          lots,
        ).list,
        VehicleRepositoryImpl(
          _VehicleApi(const {}, online: false),
          _Vehicles(),
          outbox,
          lots,
        ).list,
      ]) {
        await expectLater(list(), throwsA(isA<NetworkFailure>()));
      }
    });

    test('Security: a settings edit is queued all the same', () async {
      final queue = FakeSyncOutbox();
      final repository = ParkingSettingsRepositoryImpl(
        _SettingsApi(const {}, online: false),
        _Settings(),
        queue,
        lots,
      );

      await repository.save(_settings.copyWith(name: 'North'), base: _settings);

      expect(queue.enqueued.single.decodePayload(), {
        'name': 'North',
        'lot_id': 1,
      });
    });
  });
}
