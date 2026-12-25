import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/categories/domain/entities/category.dart';
import 'package:parking_management/features/tariffs/application/tariffs_cubit.dart';
import 'package:parking_management/features/tariffs/domain/entities/tariff.dart';
import 'package:parking_management/features/tariffs/presentation/tariffs_page.dart';

import '../../../helpers/fake_category_repository.dart';
import '../../../helpers/fake_tariff_repository.dart';
import '../../../helpers/test_app.dart';

void main() {
  late FakeTariffRepository repository;

  Future<void> pumpPage(
    WidgetTester tester, {
    Failure? listError,
    List<Tariff>? tariffs,
  }) async {
    repository = FakeTariffRepository()..listError = listError;
    if (tariffs != null) {
      repository.tariffs = tariffs;
    }
    await tester.pumpWidget(
      BlocProvider<TariffsCubit>(
        create: (_) => TariffsCubit(
          repository,
          FakeCategoryRepository(const [Category(id: 1, name: 'carro')]),
        ),
        child: testApp(const TariffsPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Success: renders tariffs with localized type and COP amount', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('Tarifas'), findsOneWidget);
    expect(find.text('carro · Por hora'), findsOneWidget);
    expect(find.text('\$3.000'), findsOneWidget);
  });

  testWidgets('Success: deactivating offers "Deshacer" that reactivates', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(repository.updates.single.active, isFalse);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(repository.updates.last.active, isTrue);
  });

  testWidgets('Failure: a failed toggle keeps the tile and shows a SnackBar', (
    tester,
  ) async {
    await pumpPage(tester);
    repository.writeError = const ValidationFailure('Invalid window');

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Invalid window'), findsOneWidget);
    expect(find.text('carro · Por hora'), findsOneWidget);
  });

  testWidgets('Success: delete is confirmed first', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byTooltip('Eliminar tarifa'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();

    expect(repository.deleted, [1]);
  });

  testWidgets('Failure: create validates amount and night window', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.byTooltip('Agregar tarifa'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa un valor mayor a 0'), findsOneWidget);
    expect(repository.tariffs, hasLength(1));
  });

  testWidgets('Failure: load error shows retry', (tester) async {
    await pumpPage(tester, listError: const NetworkFailure());

    expect(find.text('Reintentar'), findsOneWidget);
    expect(find.text('No hay conexión con el servidor'), findsOneWidget);
  });

  testWidgets('A11y: switches are labelled, targets 48dp, contrast ok', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.bySemanticsLabel(RegExp('Tarifa activa')), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  test('tariff types are all covered', () {
    expect(TariffType.values, hasLength(4));
  });

  group('two active tariffs of one type', () {
    const old = Tariff(
      id: 1,
      categoryId: 1,
      type: TariffType.hourly,
      amount: 3000,
    );
    const newer = Tariff(
      id: 2,
      categoryId: 1,
      type: TariffType.hourly,
      amount: 4000,
    );

    test('Security: only the oldest active one is charged', () {
      expect(tariffsNotCharged(const [newer, old]), {2});
      expect(
        tariffsNotCharged([
          newer,
          const Tariff(
            id: 1,
            categoryId: 1,
            type: TariffType.hourly,
            amount: 3000,
            active: false,
          ),
          const Tariff(
            id: 3,
            categoryId: 2,
            type: TariffType.hourly,
            amount: 1,
          ),
        ]),
        isEmpty,
      );
    });

    testWidgets('Success: the list marks the one that is not charged', (
      tester,
    ) async {
      await pumpPage(tester, tariffs: const [old, newer]);

      expect(
        find.textContaining('No se cobra: hay otra más antigua activa'),
        findsOneWidget,
      );
    });

    testWidgets('Failure: the form warns before a price that is not used', (
      tester,
    ) async {
      await pumpPage(tester);

      await tester.tap(find.byTooltip('Agregar tarifa'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(r'Ya hay una tarifa activa de este tipo ($3.000)'),
        findsOneWidget,
      );
    });
  });
}
