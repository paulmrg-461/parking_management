import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/capture_guide.dart';
import 'package:parking_management/core/widgets/receipt_card.dart';

import '../../helpers/test_app.dart';

/// A small phone with the largest text. The whole screens are checked with
/// real fonts in `integration_test/support/large_text_tests.dart`.
void main() {
  Future<void> pump(WidgetTester tester, Widget child, {double scale = 2}) {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    return tester.pumpWidget(
      testApp(Scaffold(body: SingleChildScrollView(child: child))),
    );
  }

  testWidgets('Success: the photo guide and its example fit', (tester) async {
    await pump(tester, const AngleGuideBanner(captured: 0));
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('guide_show_illustration')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('guide_illustration')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  const row = ReceiptRow(label: 'Entrada', value: '24/12/2026 20:41:53');

  testWidgets('Success: a receipt value goes below its label', (tester) async {
    await pump(tester, row);

    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text(row.value)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.text(row.label)).dy),
    );
  });

  testWidgets('Success: with the usual text both ends share the line', (
    tester,
  ) async {
    await pump(tester, const ReceiptRow(label: 'Total', value: '1'), scale: 1);

    expect(tester.getTopRight(find.text('1')).dx, 360);
    expect(tester.getTopLeft(find.text('Total')).dx, 0);
    expect(
      tester.getCenter(find.text('1')).dy,
      closeTo(tester.getCenter(find.text('Total')).dy, 1),
    );
  });
}
