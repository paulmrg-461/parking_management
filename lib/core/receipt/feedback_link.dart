import 'package:flutter/foundation.dart';

/// Public survey page. The link carries the unguessable per-session token
/// (`?t=`, the same one as `/evidence`). The legacy `?session=<id>&plate=<p>`
/// form (plate is the access key) is kept as the offline fallback.
const feedbackPath = '/feedback';

/// Base URL of the deployed app (set with `--dart-define=APP_URL=...`). On web
/// it falls back to the current origin; mobile needs the define to print a
/// reachable link.
const _appUrl = String.fromEnvironment('APP_URL');

Uri? publicFeedbackUri(
  int sessionId, {
  required String plate,
  String? base,
  String? token,
}) {
  if (sessionId <= 0) {
    return null;
  }
  final raw = (base ?? _appUrl).trim();
  final fallback = raw.isEmpty && kIsWeb ? Uri.base.origin : '';
  final root = raw.isNotEmpty ? raw : fallback;
  if (root.isEmpty) {
    return null;
  }
  if (token != null && token.isNotEmpty) {
    return Uri.parse(root)
        .replace(path: feedbackPath, queryParameters: {'t': token});
  }
  final normalized = plate.trim().toUpperCase();
  return Uri.parse(root).replace(
    path: feedbackPath,
    queryParameters: {
      'session': '$sessionId',
      if (normalized.isNotEmpty) 'plate': normalized,
    },
  );
}

/// Printable survey URL, or null when the app URL is not configured.
String? publicFeedbackUrl(
  int sessionId, {
  required String plate,
  String? base,
  String? token,
}) => publicFeedbackUri(
  sessionId,
  plate: plate,
  base: base,
  token: token,
)?.toString();
