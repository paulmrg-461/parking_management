import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/bay_sensors/application/bay_sensors_cubit.dart';
import 'package:parking_management/features/bay_sensors/domain/entities/bay_occupancy.dart';
import 'package:parking_management/features/bay_sensors/presentation/widgets/bay_sensor_section.dart';

import '../../../helpers/fake_bay_repository.dart';
import '../../../helpers/test_app.dart';

Widget section(
  FakeBayRepository repository, {
  int spotId = 10,
  bool canEdit = true,
}) {
  final cubit = BaySensorsCubit(repository);
  unawaited(cubit.load());
  return testApp(
    Scaffold(
      body: SingleChildScrollView(
        child: BaySensorSection(spotId: spotId, cubit: cubit, canEdit: canEdit),
      ),
    ),
  );
}

void main() {
  testWidgets('a mapped sensor shows its hub, channel and health', (
    tester,
  ) async {
    await tester.pumpWidget(
      section(
        FakeBayRepository()
          ..items = [fakeBaySensor(id: 1, spotId: 10, channel: 3)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_sensor_mapped')), findsOneWidget);
    expect(find.textContaining('Canal 3'), findsOneWidget);
    expect(find.text('Saludable'), findsOneWidget);
    expect(find.text('Ocupada'), findsOneWidget);
    expect(find.byKey(const Key('bay_sensor_unmap')), findsOneWidget);
  });

  testWidgets('an unmapped bay lists the free channels and maps one', (
    tester,
  ) async {
    final repository = FakeBayRepository()
      ..items = [
        fakeBaySensor(id: 5, spotId: null, spotCode: null, channel: 2),
      ];
    await tester.pumpWidget(section(repository));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_sensor_unmapped')), findsOneWidget);
    expect(find.text('Sensores libres'), findsOneWidget);
    expect(find.byKey(const Key('bay_sensor_map_5')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('bay_sensor_map_5')));
    await tester.tap(find.byKey(const Key('bay_sensor_map_5')));
    await tester.pumpAndSettle();
    expect(repository.mapped.single.sensorId, 5);
    expect(repository.mapped.single.spotId, 10);
  });

  testWidgets('no free channels explains what to do', (tester) async {
    await tester.pumpWidget(section(FakeBayRepository()..items = []));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'No hay sensores libres. Conecta un hub o desmapea otro canal.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('an operator sees the sensor but cannot tune it', (tester) async {
    await tester.pumpWidget(
      section(
        FakeBayRepository()..items = [fakeBaySensor(id: 1, spotId: 10)],
        canEdit: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_sensor_mapped')), findsOneWidget);
    expect(find.byKey(const Key('bay_sensor_unmap')), findsNothing);
    expect(find.byKey(const Key('bay_sensor_save_threshold')), findsNothing);
  });

  testWidgets('a failure offers a retry', (tester) async {
    final repository = FakeBayRepository()
      ..sensorsError = const NetworkFailure('offline');
    await tester.pumpWidget(section(repository));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
    repository.sensorsError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_sensor_mapped')), findsOneWidget);
  });

  testWidgets('saving a threshold sends both values', (tester) async {
    final repository = FakeBayRepository()
      ..items = [fakeBaySensor(id: 1, spotId: 10, threshold: 1800)];
    await tester.pumpWidget(section(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bay_sensor_save_threshold')));
    await tester.pumpAndSettle();
    expect(repository.thresholds.single.sensorId, 1);
    expect(repository.thresholds.single.threshold, 1800);
  });

  testWidgets('a flapping sensor is flagged', (tester) async {
    final repository = FakeBayRepository()
      ..items = [
        fakeBaySensor(id: 1, spotId: 10, health: BayHealth.flapping, flaps: 9),
      ];
    await tester.pumpWidget(section(repository));
    await tester.pumpAndSettle();
    expect(find.text('Inestable'), findsOneWidget);
    expect(find.text('9 cambios en la última hora'), findsOneWidget);
  });
}
