import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/theme/app_theme.dart';
import 'package:parking_management/core/theme/contrast.dart';
import 'package:parking_management/core/theme/tokens.dart';

void main() {
  for (final brightness in Brightness.values) {
    group('${brightness.name} theme', () {
      final theme = AppTheme.build(brightness);
      final scheme = theme.colorScheme;

      test(
        'Success: cards are flat with a hairline border and token radius',
        () {
          final card = theme.cardTheme;
          expect(card.elevation, 0);
          final shape = card.shape! as RoundedRectangleBorder;
          expect(shape.side.color, scheme.outlineVariant);
          expect(
            shape.borderRadius,
            const BorderRadius.all(Radius.circular(Radii.md)),
          );
        },
      );

      test('Success: dialogs and sheets share the large radius', () {
        final dialog = theme.dialogTheme.shape! as RoundedRectangleBorder;
        expect(
          dialog.borderRadius,
          const BorderRadius.all(Radius.circular(Radii.lg)),
        );
        expect(theme.bottomSheetTheme.showDragHandle, isTrue);
      });

      test('Success: titles and labels use one semibold weight', () {
        final text = theme.textTheme;
        for (final style in [
          text.titleLarge,
          text.titleMedium,
          text.titleSmall,
          text.labelLarge,
        ]) {
          expect(style?.fontWeight, FontWeight.w600);
        }
        expect(text.bodyMedium?.fontWeight, isNot(FontWeight.w600));
      });

      test('Security: navigation text keeps WCAG AA on its surfaces', () {
        for (final surface in [
          scheme.surface,
          scheme.surfaceContainerLow,
          scheme.surfaceContainerHigh,
        ]) {
          expect(
            contrastRatio(scheme.onSurfaceVariant, surface),
            greaterThanOrEqualTo(wcagAaNormalText),
          );
        }
        expect(
          contrastRatio(scheme.onSecondaryContainer, scheme.secondaryContainer),
          greaterThanOrEqualTo(wcagAaNormalText),
        );
        expect(
          contrastRatio(scheme.onErrorContainer, scheme.errorContainer),
          greaterThanOrEqualTo(wcagAaNormalText),
        );
      });

      test('Success: the bottom bar always labels its destinations', () {
        expect(
          theme.navigationBarTheme.labelBehavior,
          NavigationDestinationLabelBehavior.alwaysShow,
        );
      });
    });
  }
}
