// Architecture guard (ARC-07): Clean Architecture dependency rule for the
// Flutter features. No analyzer plugin: it scans lib/features with simple
// rules so `flutter test` fails the moment a layer regresses.
//
//   A  application/ and presentation/ never import infrastructure/.
//   B  presentation/ never touches serviceLocator.
//   C  presentation/ never imports domain/repositories/.
//   D  domain/ is pure Dart: no package:flutter, no infrastructure/
//      application/ or presentation/ imports.
//
// `knownViolations` are the files that still break a rule today, with the
// backlog task that removes them (ARC-01 home, ARC-02 check-in/out/loyalty,
// ARC-03 the rest). The set may only shrink: a new violation fails, and an
// entry that no longer violates fails too (delete the stale line).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _import = RegExp(r"""^import\s+['"]([^'"]+)['"]""", multiLine: true);

/// Layer of a `lib/features/<feature>/<layer>/...` path, or null when the
/// path is not inside a feature layer (DI, router, core helpers...).
String? _layerOf(String path) {
  final parts = path.replaceAll('\\', '/').split('/');
  for (var i = 0; i < parts.length - 2; i++) {
    if (parts[i] == 'lib' && parts[i + 1] == 'features') {
      final layer = i + 3 < parts.length ? parts[i + 3] : null;
      return layer;
    }
  }
  return null;
}

bool _inFeatures(String path) =>
    path.replaceAll('\\', '/').contains('lib/features/');

/// Rules broken by one file (empty when it respects the dependency rule).
Set<String> violationsOf(String path, String source) {
  if (!_inFeatures(path)) {
    return const {};
  }
  final layer = _layerOf(path);
  if (layer == null) {
    return const {};
  }
  final imports = [
    for (final match in _import.allMatches(source)) match.group(1)!,
  ];
  final broken = <String>{};
  if (layer == 'application' || layer == 'presentation') {
    if (imports.any((import) => import.contains('infrastructure/'))) {
      broken.add('A');
    }
  }
  if (layer == 'presentation') {
    if (source.contains('serviceLocator')) {
      broken.add('B');
    }
    if (imports.any((import) => import.contains('domain/repositories/'))) {
      broken.add('C');
    }
  }
  if (layer == 'domain') {
    if (imports.any(
      (import) =>
          import.startsWith('package:flutter/') ||
          import.contains('/infrastructure/') ||
          import.contains('/application/') ||
          import.contains('/presentation/'),
    )) {
      broken.add('D');
    }
  }
  return broken;
}

/// `rule|path` -> owning backlog task.
const knownViolations = <String>{
  'B|lib/features/check_in/presentation/check_in_page.dart', // ARC-02
  'C|lib/features/check_in/presentation/check_in_page.dart', // ARC-02
  'B|lib/features/check_in/presentation/widgets/plate_memory.dart', // ARC-02
  'C|lib/features/check_in/presentation/widgets/plate_memory.dart', // ARC-02
  'B|lib/features/check_out/presentation/check_out_page.dart', // ARC-02
  'C|lib/features/check_out/presentation/check_out_page.dart', // ARC-02
  'B|lib/features/check_out/presentation/desk_options.dart', // ARC-02
  'C|lib/features/check_out/presentation/desk_options.dart', // ARC-02
  'C|lib/features/check_out/presentation/payment_method_dialog.dart', // ARC-02
  'C|lib/features/check_out/presentation/widgets/session_tile.dart', // ARC-02
  'C|lib/features/check_out/presentation/widgets/sessions_list.dart', // ARC-02
  'B|lib/features/evidence/presentation/receipt_evidence_url.dart', // ARC-03
  'B|lib/features/evidence/presentation/session_evidence_sheet.dart', // ARC-03
  'C|lib/features/evidence/presentation/session_evidence_sheet.dart', // ARC-03
  'B|lib/features/feedback/presentation/receipt_feedback_url.dart', // ARC-03
  'C|lib/features/home/presentation/home_page.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/hold_sheet.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/holds_strip.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/slot_board_card.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/slot_board_view.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/slot_cell.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/slot_cells_grid.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/slot_group_section.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/slot_sheets.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/spot_cell.dart', // ARC-01
  'C|lib/features/home/presentation/widgets/spot_map.dart', // ARC-01
  'C|lib/features/loyalty/presentation/desk_loyalty_section.dart', // ARC-02
  'B|lib/features/lpr/presentation/gate_page.dart', // ARC-03
  'B|lib/features/lpr/presentation/gate_settings_page.dart', // ARC-03
  'C|lib/features/merchants/presentation/public_validation_page.dart', // ARC-03
  'B|lib/features/monthly_passes/presentation/monthly_passes_page.dart', // ARC-03
  'C|lib/features/monthly_passes/presentation/monthly_passes_page.dart', // ARC-03
  'A|lib/features/notifications/application/web_push_service.dart', // ARC-03
  'B|lib/features/notifications/presentation/notifications_page.dart', // ARC-03
  'C|lib/features/plate_scanning/presentation/inline_plate_scan.dart', // ARC-03
  'C|lib/features/plate_scanning/presentation/plate_scan_page.dart', // ARC-03
  'B|lib/features/receipt_printing/presentation/receipt_print_sheet.dart', // ARC-03
  'C|lib/features/receipt_printing/presentation/receipt_print_sheet.dart', // ARC-03
  'C|lib/features/records/presentation/records_page.dart', // ARC-03
  'C|lib/features/settings/presentation/settings_page.dart', // ARC-03
  'C|lib/features/vehicle_history/presentation/vehicle_history_page.dart', // ARC-03
  'C|lib/features/vehicle_history/presentation/widgets/history_body.dart', // ARC-03
  'B|lib/features/vehicle_history/presentation/widgets/history_session_tile.dart', // ARC-03
  'C|lib/features/vehicle_history/presentation/widgets/history_session_tile.dart', // ARC-03
};

void main() {
  group('detector', () {
    test('Success: a clean presentation file breaks no rule', () {
      const source = """import 'package:flutter/material.dart';
import '../../application/some_cubit.dart';

class X extends StatelessWidget {
  const X({super.key});
}
""";
      expect(
        violationsOf('lib/features/foo/presentation/x.dart', source),
        isEmpty,
      );
    });

    test('Failure: each rule is detected', () {
      expect(
        violationsOf(
          'lib/features/foo/presentation/x.dart',
          "import '../infrastructure/data_source.dart';\n",
        ),
        {'A'},
      );
      expect(
        violationsOf(
          'lib/features/foo/application/x.dart',
          "import '../infrastructure/data_source.dart';\n",
        ),
        {'A'},
      );
      expect(
        violationsOf(
          'lib/features/foo/presentation/x.dart',
          "final x = serviceLocator<Foo>();\n",
        ),
        {'B'},
      );
      expect(
        violationsOf(
          'lib/features/foo/presentation/x.dart',
          "import '../../bar/domain/repositories/bar_repository.dart';\n",
        ),
        {'C'},
      );
      expect(
        violationsOf(
          'lib/features/foo/domain/entity.dart',
          "import 'package:flutter/foundation.dart';\n",
        ),
        {'D'},
      );
      expect(
        violationsOf(
          'lib/features/foo/domain/entity.dart',
          "import '../application/cubit.dart';\n",
        ),
        {'D'},
      );
    });

    test('Security: files outside lib/features layers are not scanned', () {
      expect(
        violationsOf(
          'lib/app/di/injection.dart',
          "import '../features/foo/infrastructure/x.dart';\n"
              'serviceLocator.registerLazySingleton<Foo>(Foo.new);',
        ),
        isEmpty,
      );
    });
  });

  test(
    'the codebase only breaks the dependency rule where the backlog says',
    () {
      final found = <String>{};
      final root = Directory('lib/features');
      expect(root.existsSync(), isTrue, reason: 'run from the package root');
      for (final entity in root.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        if (entity.path.endsWith('.g.dart')) {
          continue;
        }
        final path = entity.path.replaceAll('\\', '/');
        final source = entity.readAsStringSync();
        for (final rule in violationsOf(path, source)) {
          found.add('$rule|$path');
        }
      }

      final unexpected = found.difference(knownViolations);
      expect(
        unexpected,
        isEmpty,
        reason:
            'New layering violations; fix them or register them with their '
            'owning task:\n  ${unexpected.join('\n  ')}',
      );

      final stale = knownViolations.difference(found);
      expect(
        stale,
        isEmpty,
        reason:
            'These entries no longer violate the rule; delete them from '
            'knownViolations:\n  ${stale.join('\n  ')}',
      );
    },
  );
}
