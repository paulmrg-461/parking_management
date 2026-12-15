import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/check_out/presentation/widgets/exit_photos_section.dart';

import '../../../../helpers/test_app.dart';

void main() {
  final png = Uint8List.fromList([137, 80, 78, 71]);

  testWidgets('Success: exit photos render thumbnails with 48dp remove', (
    tester,
  ) async {
    var removed = -1;
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ExitPhotosSection(
            enabled: true,
            photos: [png, png],
            capturing: false,
            onAdd: () {},
            onRemove: (index) => removed = index,
          ),
        ),
      ),
    );

    expect(find.text('Fotos de salida (opcional)'), findsOneWidget);
    final removeButtons = find.byTooltip('Quitar foto');
    expect(removeButtons, findsNWidgets(2));
    final size = tester.getSize(removeButtons.first);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));

    await tester.tap(removeButtons.last);
    expect(removed, 1);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('Failure: the add tile disables while capturing', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ExitPhotosSection(
            enabled: true,
            photos: [png],
            capturing: true,
            onAdd: () {},
            onRemove: (_) {},
          ),
        ),
      ),
    );

    final add = tester.widget<OutlinedButton>(
      find.byKey(const Key('damage_add_exit_photo')),
    );
    expect(add.onPressed, isNull);
  });

  testWidgets('Security: the limit disables the add tile and says so', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ExitPhotosSection(
            enabled: true,
            photos: List.filled(ExitPhotosSection.maxPhotos, png),
            capturing: false,
            onAdd: () {},
            onRemove: (_) {},
          ),
        ),
      ),
    );

    final add = tester.widget<OutlinedButton>(
      find.byKey(const Key('damage_add_exit_photo')),
    );
    expect(add.onPressed, isNull);
    expect(find.text('Máximo 5 fotos de salida'), findsOneWidget);
  });
}
