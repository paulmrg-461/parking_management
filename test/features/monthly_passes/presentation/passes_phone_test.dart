import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/filter_bar.dart';
import 'package:parking_management/features/monthly_passes/application/monthly_passes_cubit.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass.dart';
import 'package:parking_management/features/monthly_passes/presentation/monthly_passes_page.dart';
import 'package:parking_management/features/monthly_passes/presentation/widgets/passes_header.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';

import '../../../helpers/fake_monthly_pass_repository.dart';
import '../../../helpers/fake_vehicle_repository.dart';
import '../../../helpers/test_app.dart';

/// The share of the screen the list gets, with real fonts, is checked in
/// `integration_test/support/large_text_tests.dart`.
void main() {
  Future<void> pumpPage(
    WidgetTester tester, {
    Size size = const Size(360, 640),
    double scale = 1,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final passes = FakeMonthlyPassRepository()
      ..passes = [
        for (var id = 1; id <= 12; id++)
          MonthlyPass(
            id: id,
            vehicleId: id,
            startDate: DateTime(2026, 1, 1),
            endDate: DateTime(2026, 1, 31),
            amount: 100000,
          ),
      ];
    await tester.pumpWidget(
      testApp(
        BlocProvider<MonthlyPassesCubit>(
          create: (_) => MonthlyPassesCubit(
            passes,
            FakeVehicleRepository([
              for (var id = 1; id <= 12; id++)
                Vehicle(id: id, plate: 'CAR${100 + id}', categoryId: 1),
            ]),
          ),
          child: const MonthlyPassesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final list = find.byKey(const Key('passes_phone_list'));
  final toggle = find.byKey(const Key('passes_filters_toggle'));

  testWidgets('Success: the filters scroll away with the list', (tester) async {
    await pumpPage(tester);
    expect(find.byType(FilterBar), findsOneWidget);
    expect(toggle, findsNothing);

    await tester.drag(list, const Offset(0, -1200));
    await tester.pumpAndSettle();

    expect(find.byType(FilterBar).hitTestable(), findsNothing);
    expect(tester.getSize(list).height, greaterThan(500));
  });

  testWidgets('Success: a search is still there after scrolling back', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.enterText(find.byType(TextField), 'car');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await tester.drag(list, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.drag(list, const Offset(0, 4000));
    await tester.pumpAndSettle();

    expect(find.text('car'), findsOneWidget);
  });

  testWidgets('Success: with a large text a button holds the filters', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester, scale: 2);
    expect(find.byType(FilterBar), findsNothing);
    expect(find.text('Filtros'), findsOneWidget);
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(toggle),
      isSemantics(isExpanded: true, hasExpandedState: true, isButton: true),
    );
    await tester.enterText(find.byType(TextField), 'CAR105');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(FilterChip));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FilterChip));
    await tester.pumpAndSettle();
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.byType(FilterBar), findsNothing);
    expect(find.text('Filtros (2)'), findsOneWidget);
    expect(find.bySemanticsLabel('Filtros, 2 activos'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('Failure: no match offers to clear, also the search text', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.enterText(find.byType(TextField), 'QQQ');
    await tester.pumpAndSettle();
    expect(find.text('Ninguna mensualidad coincide con «QQQ»'), findsOneWidget);

    final clear = find.widgetWithText(FilledButton, 'Limpiar filtros');
    await tester.ensureVisible(clear);
    await tester.pumpAndSettle();
    await tester.tap(clear);
    await tester.pumpAndSettle();

    expect(find.text('QQQ'), findsNothing);
    expect(find.text('CAR101'), findsOneWidget);
  });

  testWidgets('Success: a phone on its side too; a desktop keeps them fixed', (
    tester,
  ) async {
    await pumpPage(tester, size: const Size(640, 360));
    expect(list, findsOneWidget);

    await pumpPage(tester, size: const Size(1280, 900), scale: 2);
    expect(list, findsNothing);
    expect(find.byType(PassesHeader), findsOneWidget);
  });
}
