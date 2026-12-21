import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/widgets/kpi_header.dart';

import '../../helpers/test_app.dart';

void main() {
  testWidgets('Success: KpiHeader shows icon, title, subtitle and trailing', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        const Scaffold(
          body: KpiHeader(
            icon: Icons.local_parking_rounded,
            title: 'Ocupación',
            subtitle: 'Tiempo real',
            trailing: Icon(Icons.refresh),
          ),
        ),
      ),
    );

    expect(find.text('Ocupación'), findsOneWidget);
    expect(find.text('Tiempo real'), findsOneWidget);
    expect(find.byIcon(Icons.local_parking_rounded), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
  });
}
