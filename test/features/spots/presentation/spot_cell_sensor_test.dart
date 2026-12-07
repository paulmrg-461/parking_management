import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/theme/status_colors.dart';
import 'package:parking_management/features/bay_sensors/domain/entities/bay_occupancy.dart';
import 'package:parking_management/features/check_out/domain/entities/slot_board.dart';
import 'package:parking_management/features/spots/domain/entities/parking_spot.dart';
import 'package:parking_management/features/spots/presentation/widgets/spot_cell_view.dart';

import '../../../helpers/test_app.dart';

ParkingSpot spot() => ParkingSpot(
  id: 10,
  code: 'A10',
  group: SlotGroup.car,
  row: 0,
  col: 0,
  active: true,
);

BayReading reading({BayState state = BayState.free, BayHealth? health}) =>
    BayReading(
      spotId: 10,
      code: 'A10',
      state: state,
      health: health ?? BayHealth.ok,
    );

Future<void> pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(testApp(Scaffold(body: Center(child: child))));
  await tester.pumpAndSettle();
}

Color dotColor(WidgetTester tester) {
  final dot = tester.widget<Container>(
    find.byKey(const Key('spot_sensor_dot')),
  );
  return (dot.decoration! as BoxDecoration).color!;
}

void main() {
  testWidgets('no sensor draws no dot', (tester) async {
    await pump(tester, SpotCellView(spot: spot()));
    expect(find.byKey(const Key('spot_sensor_dot')), findsNothing);
  });

  testWidgets('a free bay paints the success dot', (tester) async {
    await pump(tester, SpotCellView(spot: spot(), sensor: reading()));
    final context = tester.element(find.byType(SpotCellView));
    expect(dotColor(tester), StatusColors.of(context).success);
    expect(find.byTooltip('Sensor: bahía libre'), findsOneWidget);
  });

  testWidgets('an occupied bay paints the primary dot', (tester) async {
    await pump(
      tester,
      SpotCellView(
        spot: spot(),
        sensor: reading(state: BayState.occupied),
      ),
    );
    final context = tester.element(find.byType(SpotCellView));
    expect(dotColor(tester), Theme.of(context).colorScheme.primary);
  });

  testWidgets('a stale sensor warns instead of claiming free', (tester) async {
    await pump(
      tester,
      SpotCellView(
        spot: spot(),
        sensor: reading(state: BayState.free, health: BayHealth.stale),
      ),
    );
    final context = tester.element(find.byType(SpotCellView));
    expect(dotColor(tester), StatusColors.of(context).warning);
    expect(find.byTooltip('Sensor: sin datos recientes'), findsOneWidget);
  });

  testWidgets('a fault paints the error colour', (tester) async {
    await pump(
      tester,
      SpotCellView(
        spot: spot(),
        sensor: reading(state: BayState.unknown, health: BayHealth.fault),
      ),
    );
    final context = tester.element(find.byType(SpotCellView));
    expect(dotColor(tester), Theme.of(context).colorScheme.error);
  });

  testWidgets('the sensor never changes the bay text', (tester) async {
    await pump(
      tester,
      SpotCellView(
        spot: spot(),
        primary: 'ABC123',
        secondary: 'Libre',
        sensor: reading(state: BayState.occupied),
      ),
    );
    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('Libre'), findsOneWidget);
  });
}
