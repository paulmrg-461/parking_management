import 'package:flutter/foundation.dart';

/// Public page that shows a session's evidence. The link carries an
/// unguessable per-session token (`?t=`), so it is only useful to whoever
/// holds the receipt. The legacy `?session=<id>` form (plate typed by the
/// customer) is kept as the offline fallback.
const evidencePath = '/evidence';
const policiesPath = '/policies';

/// Base URL of the deployed app (set with `--dart-define=APP_URL=...`). On web
/// it falls back to the current origin; mobile needs the define to print a
/// reachable link.
const _appUrl = String.fromEnvironment('APP_URL');

Uri? publicEvidenceUri(int sessionId, {String? base, String? token}) {
  final raw = (base ?? _appUrl).trim();
  final fallback = raw.isEmpty && kIsWeb ? Uri.base.origin : '';
  final root = raw.isNotEmpty ? raw : fallback;
  if (root.isEmpty) {
    return null;
  }
  final parsed = Uri.parse(root);
  return parsed.replace(
    path: evidencePath,
    queryParameters: token == null || token.isEmpty
        ? {'session': '$sessionId'}
        : {'t': token},
  );
}

/// Printable evidence URL, or null when the app URL is not configured. With a
/// [token] the link is `/evidence?t=<token>`; without it, the legacy session
/// link whose plate the customer types.
String? publicEvidenceUrl(int sessionId, {String? base, String? token}) =>
    publicEvidenceUri(sessionId, base: base, token: token)?.toString();
