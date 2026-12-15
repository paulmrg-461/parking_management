import 'package:cross_file/cross_file.dart';

/// Port for attaching optional exit photos to a closed parking session.
abstract class ExitEvidenceRepository {
  Future<int> attach({
    required int sessionId,
    required List<XFile> photos,
    required String clientRef,
  });
}
