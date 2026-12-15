import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/bay_sensors/application/bay_settings_cubit.dart';
import 'package:parking_management/features/bay_sensors/presentation/widgets/bay_settings_sheet.dart';

import '../../../helpers/fake_bay_repository.dart';
import '../../../helpers/test_app.dart';

Widget opener(FakeBayRepository repository) {
  final cubit = BaySettingsCubit(repository);
  return testApp(
    Scaffold(
      body: Builder(
        builder: (context) => Center(
          child: FilledButton(
            key: const Key('open_settings'),
            onPressed: () => showBaySettingsSheet(context, cubit),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('shows the five limits and saves the edited ones', (
    tester,
  ) async {
    final repository = FakeBayRepository();
    await tester.pumpWidget(opener(repository));
    await tester.tap(find.byKey(const Key('open_settings')));
    await tester.pumpAndSettle();
    expect(find.text('Ajustes de sensores'), findsOneWidget);
    expect(find.text('Antirrebote (s)'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    // Raise the debounce one step (5 s) and save.
    final row = find.ancestor(
      of: find.text('Antirrebote (s)'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: row.first, matching: find.byIcon(Icons.add)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('bay_settings_save')));
    await tester.pumpAndSettle();
    expect(repository.savedSettings.single.debounceSeconds, 25);
  });

  testWidgets('a read failure offers a retry that recovers', (tester) async {
    final repository = FakeBayRepository()
      ..settingsError = const NetworkFailure('offline');
    await tester.pumpWidget(opener(repository));
    await tester.tap(find.byKey(const Key('open_settings')));
    await tester.pumpAndSettle();
    expect(find.text('Reintentar'), findsOneWidget);
    repository.settingsError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.text('Ajustes de sensores'), findsOneWidget);
    expect(find.text('Antirrebote (s)'), findsOneWidget);
  });

  testWidgets('the sheet explains that sensors are advisory', (tester) async {
    await tester.pumpWidget(opener(FakeBayRepository()));
    await tester.tap(find.byKey(const Key('open_settings')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Los sensores son informativos: nunca cambian la capacidad ni '
        'cierran sesiones.',
      ),
      findsOneWidget,
    );
  });
}
