import 'package:cross_file/cross_file.dart';

import '../domain/repositories/exit_evidence_repository.dart';

/// Uploads the optional exit photos after a successful online check-out.
/// The customer already paid, so it NEVER throws: over the limits or on any
/// error nothing is attached and the caller gets null (it tells the operator).
class AttachExitEvidence {
  const AttachExitEvidence(this._repository);

  static const maxPhotos = 5;
  static const maxPhotoBytes = 5 * 1024 * 1024;

  final ExitEvidenceRepository _repository;

  Future<int?> call({
    required int sessionId,
    required List<XFile> photos,
    required String clientRef,
  }) async {
    if (photos.isEmpty || photos.length > maxPhotos) {
      return null;
    }
    try {
      if (await _anyTooLarge(photos)) {
        return null;
      }
      return await _repository.attach(
        sessionId: sessionId,
        photos: photos,
        clientRef: clientRef,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> _anyTooLarge(List<XFile> photos) async {
    for (final photo in photos) {
      if ((await photo.readAsBytes()).length > maxPhotoBytes) {
        return true;
      }
    }
    return false;
  }
}
