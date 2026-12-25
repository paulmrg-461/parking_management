import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/evidence/domain/entities/public_evidence.dart';
import 'package:parking_management/features/evidence/domain/entities/session_evidence.dart';

void main() {
  test('Success: public media parses entry and exit phases', () {
    final exit = EvidenceMedia.fromJson({
      'url': 'https://x/1.jpg',
      'taken_at': '2026-12-01T10:00:00Z',
      'phase': 'exit',
    });
    final missing = EvidenceMedia.fromJson({
      'url': 'https://x/2.jpg',
      'taken_at': '2026-12-01T10:00:00Z',
    });
    expect(exit.phase, EvidencePhase.exit);
    expect(missing.phase, EvidencePhase.entry);
  });
}
