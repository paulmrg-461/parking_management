import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/error_banner.dart';

import '../../helpers/test_app.dart';

void main() {
  testWidgets('Success: the banner renders the message in a live region', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        const Scaffold(body: ErrorBanner(message: 'El servidor no responde')),
      ),
    );

    expect(find.text('El servidor no responde'), findsOneWidget);
    final semantics = tester.getSemantics(find.text('El servidor no responde'));
    expect(semantics.hasFlag(SemanticsFlag.isLiveRegion), isTrue);
  });

  testWidgets('A11y: the message meets the contrast guideline', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      testApp(const Scaffold(body: ErrorBanner(message: 'Sin conexión'))),
    );

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
