import 'package:flutter/widgets.dart';

/// Opens the evidence sheet for a session. The route builder supplies the
/// implementation (it may resolve a repository); tests pass a fake.
typedef EvidenceLauncher = Future<void> Function(
  BuildContext context,
  int sessionId,
  String plate,
);
