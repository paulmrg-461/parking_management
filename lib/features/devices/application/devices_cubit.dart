import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/lot_device.dart';
import '../domain/repositories/device_repository.dart';

sealed class DevicesState extends Equatable {
  const DevicesState();
  @override
  List<Object?> get props => const [];
}

final class DevicesLoading extends DevicesState {
  const DevicesLoading();
}

final class DevicesFailure extends DevicesState {
  const DevicesFailure(this.failure);
  final Failure failure;
  @override
  List<Object?> get props => [failure];
}

final class DevicesLoaded extends DevicesState {
  const DevicesLoaded(this.list, {this.submission = const SubmissionIdle()});

  final DeviceList list;
  final Submission submission;

  DevicesLoaded copyWith({DeviceList? list, Submission? submission}) =>
      DevicesLoaded(
        list ?? this.list,
        submission: submission ?? this.submission,
      );

  DevicesLoaded withDevices(List<LotDevice> devices) => copyWith(
    list: DeviceList(offlineMinutes: list.offlineMinutes, devices: devices),
  );

  /// The list with [saved] added, or in place of the row it updates.
  DevicesLoaded withDevice(LotDevice saved) => withDevices([
    for (final device in list.devices) device.id == saved.id ? saved : device,
    if (list.devices.every((device) => device.id != saved.id)) saved,
  ]);

  @override
  List<Object?> get props => [list.devices, list.offlineMinutes, submission];
}

class DevicesCubit extends ResilientCubit<DevicesState>
    with SingleFlight<DevicesState> {
  DevicesCubit(this._repository) : super(const DevicesLoading());

  final DeviceRepository _repository;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  Future<void> load() async {
    final token = ++_listToken;
    emit(const DevicesLoading());
    try {
      final list = await _repository.list();
      if (token == _listToken) emit(DevicesLoaded(list));
    } on Failure catch (failure) {
      if (token == _listToken) emit(DevicesFailure(failure));
    }
  }

  /// `null` when it failed or another write was running.
  Future<LotDevice?> register(DeviceKind kind, String name) =>
      _submitKey(() => _repository.register(kind: kind, name: name));

  /// Single flight matters here: a second rotation would revoke the key that
  /// the first one is showing.
  Future<LotDevice?> rotate(int id) => _submitKey(() => _repository.rotate(id));

  Future<void> toggle(LotDevice device) => _submitAndRefresh(
    () => _repository.update(device.id, enabled: !device.enabled),
    (loaded, updated) => loaded.withDevice(updated),
  );

  Future<void> rename(LotDevice device, String name) => _submitAndRefresh(
    () => _repository.update(device.id, name: name),
    (loaded, updated) => loaded.withDevice(updated),
  );

  Future<void> delete(int id) => _submitAndRefresh(
    () => _repository.delete(id),
    (loaded, _) => loaded.withDevices([
      for (final device in loaded.list.devices)
        if (device.id != id) device,
    ]),
  );

  Future<void> setOfflineMinutes(int minutes) => _submit<int>(
    () => _repository.setOfflineMinutes(minutes),
    (loaded, saved) => loaded.copyWith(
      list: DeviceList(offlineMinutes: saved, devices: loaded.list.devices),
      submission: const SubmissionSucceeded<Object?>(null),
    ),
  );

  Future<List<DeviceEvent>> events(int? deviceId) =>
      _repository.events(deviceId);

  /// The key travels in the outcome only: the list never keeps it.
  Future<LotDevice?> _submitKey(Future<LotDevice> Function() write) async {
    final device = await _submit(
      write,
      (loaded, device) => loaded
          .withDevice(device.withoutKey())
          .copyWith(submission: SubmissionSucceeded<LotDevice>(device)),
    );
    if (device != null) await _refresh();
    return device;
  }

  Future<void> _submitAndRefresh<T>(
    Future<T> Function() write,
    DevicesLoaded Function(DevicesLoaded loaded, T result) apply,
  ) async {
    final committed = await _submit(
      () async => (await write(),),
      (loaded, result) => apply(
        loaded,
        result.$1,
      ).copyWith(submission: const SubmissionSucceeded<Object?>(null)),
    );
    if (committed != null) await _refresh();
  }

  /// Runs one write at a time and reflects its answer with [apply] on the
  /// state that is on screen by then. `null` when it was not committed.
  Future<T?> _submit<T extends Object>(
    Future<T> Function() write,
    DevicesLoaded Function(DevicesLoaded loaded, T result) apply,
  ) async {
    final current = state;
    if (current is! DevicesLoaded) return null;
    return singleFlight<T?>(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final result = await write();
        emit(apply(latestOr(current), result));
        return result;
      } on Failure catch (failure) {
        emit(
          latestOr(current).copyWith(submission: SubmissionFailed.of(failure)),
        );
        return null;
      }
    });
  }

  /// Best effort: the committed change is already on the list.
  Future<void> _refresh() async {
    final token = ++_listToken;
    try {
      final list = await _repository.list();
      final latest = state;
      if (token == _listToken && latest is DevicesLoaded) {
        emit(latest.copyWith(list: list));
      }
    } on Failure {
      // Keep the list on screen; the next load refreshes it.
    }
  }
}
