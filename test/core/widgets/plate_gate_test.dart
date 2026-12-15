import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/plate_gate.dart';

import '../../helpers/test_app.dart';

void main() {
  Widget gate({
    TextEditingController? controller,
    bool busy = false,
    String? error,
    String? blocked,
    ValueChanged<String>? onSubmit,
  }) => testApp(
    Scaffold(
      body: PlateGate(
        title: 'Ver evidencias',
        helper: 'Escribe la placa del recibo',
        submitLabel: 'Continuar',
        fieldKey: const Key('gate_plate'),
        submitKey: const Key('gate_submit'),
        controller: controller,
        busy: busy,
        errorMessage: error,
        blockedMessage: blocked,
        onSubmit: onSubmit ?? (_) {},
      ),
    ),
  );

  testWidgets('Success: submits the normalized plate', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    String? sent;
    await tester.pumpWidget(gate(controller: controller, onSubmit: (v) => sent = v));

    await tester.enterText(find.byKey(const Key('gate_plate')), 'abc123');
    await tester.tap(find.byKey(const Key('gate_submit')));
    await tester.pump();

    expect(sent, 'ABC123');
  });

  testWidgets('Failure: error is announced and button stays reachable', (
    tester,
  ) async {
    await tester.pumpWidget(gate(error: 'La placa no coincide'));

    expect(find.text('La placa no coincide'), findsOneWidget);
    final live = tester.widget<Semantics>(
      find.ancestor(
        of: find.text('La placa no coincide'),
        matching: find.byType(Semantics),
      ).first,
    );
    expect(live.properties.liveRegion, isTrue);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('Success: busy shows a spinner and disables the action', (
    tester,
  ) async {
    await tester.pumpWidget(gate(busy: true));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('gate_submit')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('Security: a blocked link shows its message instead of a form', (
    tester,
  ) async {
    await tester.pumpWidget(gate(blocked: 'Este enlace no es válido'));

    expect(find.text('Este enlace no es válido'), findsOneWidget);
    expect(find.byKey(const Key('gate_plate')), findsNothing);
  });
}
