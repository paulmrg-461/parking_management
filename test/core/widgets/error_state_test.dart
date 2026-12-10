import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/error_state.dart';

import '../../helpers/test_app.dart';

void main() {
  testWidgets('Success: the compact variant shows the message and a retry', (
    tester,
  ) async {
    var retries = 0;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ErrorState.compact(
            title: 'Ocupación no disponible',
            message: 'Sin conexión',
            onRetry: () => retries++,
          ),
        ),
      ),
    );

    expect(find.text('Ocupación no disponible'), findsOneWidget);
    expect(find.text('Sin conexión'), findsOneWidget);

    final semantics = tester.getSemantics(find.text('Sin conexión'));
    expect(semantics.hasFlag(SemanticsFlag.isLiveRegion), isTrue);

    await tester.tap(find.text('Reintentar'));
    expect(retries, 1);
  });

  testWidgets('A11y: the compact retry meets the 48 dp target', (tester) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ErrorState.compact(message: 'Sin conexión', onRetry: () {}),
        ),
      ),
    );

    final size = tester.getSize(find.byType(TextButton));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets('the page variant keeps the big icon and the title', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ErrorState(message: 'Sin conexión', onRetry: () {}),
        ),
      ),
    );

    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
