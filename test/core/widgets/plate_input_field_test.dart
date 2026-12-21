import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/region/country.dart';
import 'package:parking_management/core/region/lot_region.dart';
import 'package:parking_management/core/widgets/plate_input_field.dart';

import '../../helpers/test_app.dart';

Future<TextEditingController> _pump(
  WidgetTester tester, {
  Country? country,
  bool formatHint = true,
}) async {
  final controller = TextEditingController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    testApp(
      Scaffold(
        body: PlateInputField(
          controller: controller,
          country: country,
          formatHint: formatHint,
        ),
      ),
    ),
  );
  return controller;
}

void main() {
  tearDown(() => LotRegion.configure(Country.co));

  testWidgets('Success: a Mercosur plate in Brazil is clean and quiet', (
    tester,
  ) async {
    final controller = await _pump(tester, country: Country.br);

    await tester.enterText(find.byType(TextFormField), 'abc-1d23');
    await tester.pump();

    expect(controller.text, 'ABC1D23');
    expect(find.textContaining('poco común'), findsNothing);
  });

  testWidgets('Failure: an unusual Colombian plate shows an advisory hint', (
    tester,
  ) async {
    final controller = await _pump(tester);

    await tester.enterText(find.byType(TextFormField), 'r12345');
    await tester.pump();

    expect(controller.text, 'R12345');
    expect(
      find.text('Placa poco común en Colombia. Verifícala; puedes continuar.'),
      findsOneWidget,
    );
  });

  testWidgets('Security: the ambient lot country drives the rule', (
    tester,
  ) async {
    LotRegion.configure(Country.us);
    final controller = await _pump(tester);

    await tester.enterText(find.byType(TextFormField), '7abc-123');
    await tester.pump();

    expect(controller.text, '7ABC123');
    expect(find.textContaining('poco común'), findsNothing);
  });

  testWidgets('Success: without the hint flag nothing is shown', (
    tester,
  ) async {
    await _pump(tester, formatHint: false);

    await tester.enterText(find.byType(TextFormField), 'r12345');
    await tester.pump();

    expect(find.textContaining('poco común'), findsNothing);
  });

  testWidgets('Success: Enter submits the plate once', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var submitted = 0;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: PlateInputField(
            controller: controller,
            autofocusOnDesktop: true,
            onSubmitted: (_) => submitted++,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextFormField), 'abc123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(submitted, 1);
  });
}
