import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/damage_comparison/application/attach_exit_evidence.dart';
import 'package:parking_management/features/damage_comparison/domain/repositories/exit_evidence_repository.dart';

class _FakeRemote implements ExitEvidenceRepository {
  int calls = 0;
  int? count = 2;
  Object? error;

  @override
  Future<int> attach({
    required int sessionId,
    required List<XFile> photos,
    required String clientRef,
  }) async {
    calls++;
    final failure = error;
    if (failure != null) throw failure;
    return count!;
  }
}

void main() {
  final photos = [
    XFile.fromData(Uint8List.fromList([1, 2, 3]), name: 'a.jpg', path: 'a.jpg'),
  ];

  test('attaches and returns the count', () async {
    final remote = _FakeRemote();
    expect(
      await AttachExitEvidence(remote)(
        sessionId: 1,
        photos: photos,
        clientRef: 'ref',
      ),
      2,
    );
    expect(remote.calls, 1);
  });

  test('no photos does nothing', () async {
    final remote = _FakeRemote();
    expect(
      await AttachExitEvidence(remote)(
        sessionId: 1,
        photos: const [],
        clientRef: 'ref',
      ),
      isNull,
    );
    expect(remote.calls, 0);
  });

  test('over five photos is not uploaded and reports the failure', () async {
    final remote = _FakeRemote();
    expect(
      await AttachExitEvidence(remote)(
        sessionId: 1,
        photos: List.filled(6, photos.first),
        clientRef: 'ref',
      ),
      isNull,
    );
    expect(remote.calls, 0);
  });

  test('a photo over 5 MB is not uploaded and reports the failure', () async {
    final remote = _FakeRemote();
    final heavy = XFile.fromData(Uint8List(5 * 1024 * 1024 + 1), name: 'b.jpg');
    expect(
      await AttachExitEvidence(remote)(
        sessionId: 1,
        photos: [photos.first, heavy],
        clientRef: 'ref',
      ),
      isNull,
    );
    expect(remote.calls, 0);
  });

  test('an unexpected error returns null', () async {
    final remote = _FakeRemote()..error = StateError('disk');
    expect(
      await AttachExitEvidence(remote)(
        sessionId: 1,
        photos: photos,
        clientRef: 'ref',
      ),
      isNull,
    );
  });

  test('a repository failure returns null', () async {
    final remote = _FakeRemote()..error = const NetworkFailure('offline');
    expect(
      await AttachExitEvidence(remote)(
        sessionId: 1,
        photos: photos,
        clientRef: 'ref',
      ),
      isNull,
    );
  });
}
