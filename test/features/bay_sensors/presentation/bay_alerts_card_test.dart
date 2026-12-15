import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/bay_sensors/application/bay_occupancy_cubit.dart';
import 'package:parking_management/features/bay_sensors/domain/entities/bay_occupancy.dart';
import 'package:parking_management/features/bay_sensors/presentation/widgets/bay_alerts_card.dart';

import '../../../helpers/fake_bay_repository.dart';
import '../../../helpers/test_app.dart';

BayMismatch mismatch({int id = 1, BayMismatchKind? kind, String? plate}) =>
    BayMismatch(
      id: id,
      spotId: 10,
      code: 'A10',
      kind: kind ?? BayMismatchKind.occupiedUnassigned,
      plate: plate,
      openedAt: DateTime.now().subtract(const Duration(minutes: 12)),
    );

Widget card(FakeBayRepository repository) => testApp(
  BlocProvider<BayOccupancyCubit>(
    create: (_) {
      final cubit = BayOccupancyCubit(repository);
      unawaited(cubit.load());
      return cubit;
    },
    child: const Scaffold(body: BayAlertsCard()),
  ),
);

void main() {
  testWidgets('lists each discrepancy with its kind', (tester) async {
    await tester.pumpWidget(
      card(
        FakeBayRepository()
          ..occupancyValue = fakeBayOccupancy(
            bays: [
              BayReading(
                spotId: 10,
                code: 'A10',
                state: BayState.occupied,
                health: BayHealth.ok,
              ),
            ],
            mismatches: [
              mismatch(id: 1),
              mismatch(id: 2, kind: BayMismatchKind.assignedEmpty),
            ],
          ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_alerts_card')), findsOneWidget);
    expect(find.text('A10 · Ocupada sin sesión'), findsOneWidget);
    expect(find.text('A10 · Sesión sin vehículo'), findsOneWidget);
  });

  testWidgets('no discrepancies means no card', (tester) async {
    await tester.pumpWidget(
      card(FakeBayRepository()..occupancyValue = fakeBayOccupancy()),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_alerts_card')), findsNothing);
  });

  testWidgets('dismissing a row sends it and hides it', (tester) async {
    final repository = FakeBayRepository()
      ..occupancyValue = fakeBayOccupancy(
        bays: [
          BayReading(
            spotId: 10,
            code: 'A10',
            state: BayState.occupied,
            health: BayHealth.ok,
          ),
        ],
        mismatches: [mismatch(id: 7)],
      );
    await tester.pumpWidget(card(repository));
    await tester.pumpAndSettle();
    repository.occupancyValue = fakeBayOccupancy(
      bays: [
        BayReading(
          spotId: 10,
          code: 'A10',
          state: BayState.occupied,
          health: BayHealth.ok,
        ),
      ],
    );
    await tester.tap(find.byKey(const Key('bay_mismatch_dismiss_7')));
    await tester.pumpAndSettle();
    expect(repository.dismissed, [7]);
    expect(find.byKey(const Key('bay_alerts_card')), findsNothing);
  });

  testWidgets('sensors off draws nothing', (tester) async {
    await tester.pumpWidget(
      card(
        FakeBayRepository()
          ..occupancyValue = fakeBayOccupancy(sensorsEnabled: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_alerts_card')), findsNothing);
  });

  testWidgets('a read failure is silent: the card is advisory', (tester) async {
    await tester.pumpWidget(
      card(
        FakeBayRepository()..occupancyError = const NetworkFailure('offline'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bay_alerts_card')), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });
}
