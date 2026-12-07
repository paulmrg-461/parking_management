import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/bay_sensors/application/bay_settings_cubit.dart';
import 'package:parking_management/features/bay_sensors/domain/entities/bay_sensor.dart';

import '../../../helpers/fake_bay_repository.dart';

void main() {
  test('load reads the effective settings', () async {
    final cubit = BaySettingsCubit(
      FakeBayRepository()
        ..settingsValue = const BaySensorSettings(
          debounceSeconds: 30,
          staleMinutes: 10,
          flapPerHour: 15,
          mismatchGraceMinutes: 5,
          cooldownMinutes: 45,
        ),
    );
    await cubit.load();
    final state = cubit.state as BaySettingsLoaded;
    expect(state.settings.debounceSeconds, 30);
    expect(state.settings.cooldownMinutes, 45);
    await cubit.close();
  });

  test('a read failure keeps the retry path', () async {
    final cubit = BaySettingsCubit(
      FakeBayRepository()..settingsError = const NetworkFailure('offline'),
    );
    await cubit.load();
    expect(cubit.state, isA<BaySettingsFailure>());
    await cubit.close();
  });

  test('save sends the values and keeps the saved copy', () async {
    final repository = FakeBayRepository();
    final cubit = BaySettingsCubit(repository);
    await cubit.load();
    await cubit.save(
      const BaySensorSettings(
        debounceSeconds: 25,
        staleMinutes: 8,
        flapPerHour: 20,
        mismatchGraceMinutes: 4,
        cooldownMinutes: 60,
      ),
    );
    expect(repository.savedSettings.single.debounceSeconds, 25);
    final state = cubit.state as BaySettingsLoaded;
    expect(state.settings.flapPerHour, 20);
    expect(state.submission, isA<SubmissionSucceeded>());
    await cubit.close();
  });

  test('a rejected save reports it and keeps the form values', () async {
    final repository = FakeBayRepository();
    final cubit = BaySettingsCubit(repository);
    await cubit.load();
    repository.settingsError = const ValidationFailure('out of range');
    await cubit.save(const BaySensorSettings(debounceSeconds: 999));
    final state = cubit.state as BaySettingsLoaded;
    expect(state.settings.debounceSeconds, 20);
    expect(state.submission, isA<SubmissionFailed>());
    await cubit.close();
  });

  test('save before the settings load does nothing', () async {
    final repository = FakeBayRepository();
    final cubit = BaySettingsCubit(repository);
    await cubit.save(const BaySensorSettings(debounceSeconds: 25));
    expect(repository.savedSettings, isEmpty);
    await cubit.close();
  });
}
