import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/devices/application/devices_cubit.dart';
import 'package:parking_management/features/devices/domain/entities/lot_device.dart';

import '../../../helpers/fake_device_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeDeviceRepository {
  final writes = Gate();

  @override
  Future<LotDevice> register({
    required DeviceKind kind,
    required String name,
  }) async {
    final device = await super.register(kind: kind, name: name);
    await writes.pass();
    return device;
  }

  @override
  Future<LotDevice> rotate(int id) async {
    final device = await super.rotate(id);
    await writes.pass();
    return device;
  }
}

void main() {
  late _GatedRepository repository;
  late DevicesCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = DevicesCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  DevicesLoaded loaded() => cubit.state as DevicesLoaded;

  test('Security: a double tap registers one device', () async {
    repository.writes.hold();
    final first = cubit.register(DeviceKind.camera, 'Salida');
    final second = cubit.register(DeviceKind.camera, 'Salida');
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    final keys = await Future.wait([first, second]);

    expect(repository.registerCalls, 1);
    expect(keys.first?.apiKey, 'pkd_key');
    expect(keys.last, isNull);
  });

  test('Security: a double tap rotates once, so the shown key works', () async {
    repository.writes.hold();
    final first = cubit.rotate(1);
    final second = cubit.rotate(1);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.rotateCalls, 1);
  });

  test('Failure: committed changes are shown without the refresh', () async {
    repository.loadError = const NetworkFailure('offline');

    await cubit.register(DeviceKind.camera, 'Salida');
    expect(loaded().list.devices.map((device) => device.id), [1, 2]);
    expect(loaded().submission, isA<SubmissionSucceeded<LotDevice>>());
    expect(
      loaded().list.devices.last.apiKey,
      isNull,
      reason: 'the key is only handed over once',
    );

    await cubit.delete(1);
    expect(loaded().list.devices.map((device) => device.id), [2]);
  });
}
