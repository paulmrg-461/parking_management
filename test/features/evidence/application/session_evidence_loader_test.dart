import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/evidence/application/session_evidence_loader.dart';
import 'package:parking_management/features/evidence/domain/entities/session_evidence.dart';

import '../../../helpers/fake_session_evidence_repository.dart';

void main() {
  test('Success: returns the evidence of the requested session', () async {
    final repository = FakeSessionEvidenceRepository([
      SessionEvidence(
        id: 1,
        path: 's1/0.jpg',
        kind: EvidenceKind.photo,
        takenAt: DateTime(2026, 11, 9, 10),
      ),
    ]);
    final loader = SessionEvidenceLoader(repository);

    final items = await loader.listForSession(1);

    expect(items.single.path, 's1/0.jpg');
    expect(repository.calls, 1);
  });

  test('Failure: a repository failure propagates unchanged', () async {
    final repository = FakeSessionEvidenceRepository()
      ..error = const NetworkFailure('offline');
    final loader = SessionEvidenceLoader(repository);

    await expectLater(
      loader.listForSession(1),
      throwsA(isA<NetworkFailure>()),
    );
  });
}
