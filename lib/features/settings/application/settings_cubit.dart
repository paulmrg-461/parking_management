import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/parking_settings.dart';
import '../domain/entities/region_status.dart';
import '../domain/repositories/parking_settings_repository.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class SettingsState extends Equatable {
  const SettingsState();

  @override
  List<Object?> get props => const [];
}

final class SettingsInitial extends SettingsState {
  const SettingsInitial();
}

final class SettingsLoading extends SettingsState {
  const SettingsLoading();
}

final class SettingsLoaded extends SettingsState {
  const SettingsLoaded(
    this.settings, {
    this.submission = const SubmissionIdle(),
    this.region,
  });

  final ParkingSettings settings;
  final Submission submission;

  /// Currency lock / invoicing state; `null` when unknown (offline or not an
  /// admin): the page then keeps the region pickers disabled.
  final RegionStatus? region;

  @override
  List<Object?> get props => [settings, submission, region];
}

/// The record itself could not be loaded (action errors never land here).
final class SettingsFailure extends SettingsState {
  const SettingsFailure(this.message, {this.failure});

  SettingsFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

class SettingsCubit extends ResilientCubit<SettingsState> {
  SettingsCubit(this._repository) : super(const SettingsInitial());

  final ParkingSettingsRepository _repository;

  Future<void> load() async {
    emit(const SettingsLoading());
    try {
      final region = _region();
      final settings = await _repository.load();
      emit(SettingsLoaded(settings, region: await region));
    } on Failure catch (failure) {
      emit(SettingsFailure.of(failure));
    }
  }

  /// Best effort: the form works without it, only the region pickers wait.
  Future<RegionStatus?> _region() async {
    try {
      return await _repository.regionStatus();
    } on Failure {
      return null;
    }
  }

  /// [base] is the record the form was filled from.
  Future<void> save(ParkingSettings settings, {ParkingSettings? base}) =>
      _submit(() => _repository.save(settings, base: base));

  Future<void> uploadLogo(Uint8List bytes) =>
      _submit(() => _repository.uploadLogo(bytes));

  Future<void> uploadCover(Uint8List bytes) =>
      _submit(() => _repository.uploadCover(bytes));

  /// Loads the server default template (throws a Failure when offline).
  Future<String> resetLegalPolicy() => _repository.resetLegalPolicy();

  /// Keeps the form data on screen while a submission runs; a failing
  /// action reports through [SubmissionFailed] instead of wiping state.
  Future<void> _submit(Future<ParkingSettings> Function() action) async {
    final current = state;
    final settings = current is SettingsLoaded
        ? current.settings
        : ParkingSettings.defaults();
    final region = current is SettingsLoaded ? current.region : null;
    emit(
      SettingsLoaded(
        settings,
        submission: const SubmissionInProgress(),
        region: region,
      ),
    );
    try {
      final updated = await action();
      final fresh = await _region() ?? region;
      emit(
        SettingsLoaded(
          updated,
          submission: SubmissionSucceeded(updated),
          region: fresh,
        ),
      );
    } on Failure catch (failure) {
      emit(
        SettingsLoaded(
          settings,
          submission: SubmissionFailed.of(failure),
          region: region,
        ),
      );
    }
  }
}
