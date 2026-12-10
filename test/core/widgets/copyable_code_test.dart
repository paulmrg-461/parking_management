import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/copyable_code.dart';

import '../../helpers/test_app.dart';

void main() {
  testWidgets('Success: tapping the button copies the raw code', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') calls.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: CopyableCode(
            code: '4821',
            text: '#4821',
            label: 'Código de reserva',
            copyTooltip: 'Copiar código',
            copiedMessage: 'Código copiado',
            valueKey: Key('code_value'),
            buttonKey: Key('code_button'),
          ),
        ),
      ),
    );

    expect(find.text('#4821'), findsOneWidget);
    await tester.tap(find.byKey(const Key('code_button')));
    await tester.pumpAndSettle();

    expect(calls, hasLength(1));
    expect((calls.single.arguments as Map)['text'], '4821');
    expect(find.text('Código copiado'), findsOneWidget);
  });

  testWidgets('A11y: the copy button meets the 48 dp target', (tester) async {
    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: CopyableCode(
            code: '1',
            text: '#1',
            label: 'Código',
            copyTooltip: 'Copiar',
            copiedMessage: 'Copiado',
            buttonKey: Key('code_button'),
          ),
        ),
      ),
    );

    final size = tester.getSize(find.byKey(const Key('code_button')));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets('the code is exposed to the screen reader as a label', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: CopyableCode(
            code: '77',
            text: '#77',
            label: 'Código',
            copyTooltip: 'Copiar',
            copiedMessage: 'Copiado',
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('Código #77'), findsOneWidget);
  });
}
