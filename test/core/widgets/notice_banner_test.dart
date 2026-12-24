import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/notice_banner.dart';

import '../../helpers/test_app.dart';

Widget _banner({NoticeTone tone = NoticeTone.warning}) => Scaffold(
  body: NoticeBanner(
    tone: tone,
    title: 'El cobro está guardado',
    lines: const ['Puedes reintentar'],
    action: FilledButton(onPressed: () {}, child: const Text('Reintentar')),
  ),
);

void main() {
  testWidgets('Success: the text is one live region, apart from the action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(testApp(_banner()));

    final node = tester.getSemantics(find.text('El cobro está guardado'));
    expect(node.hasFlag(SemanticsFlag.isLiveRegion), isTrue);
    expect(node.label, 'El cobro está guardado\nPuedes reintentar');
    expect(
      tester
          .getSemantics(find.widgetWithText(FilledButton, 'Reintentar'))
          .hasFlag(SemanticsFlag.isLiveRegion),
      isFalse,
    );
    handle.dispose();
  });

  for (final tone in NoticeTone.values) {
    for (final brightness in Brightness.values) {
      testWidgets('A11y: ${tone.name} is readable in ${brightness.name}', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          testApp(_banner(tone: tone), brightness: brightness),
        );

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        handle.dispose();
      });
    }
  }
}
