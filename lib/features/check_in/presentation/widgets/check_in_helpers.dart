import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../domain/entities/parking_session.dart';

/// The open session for [plate] among [sessions] (spaces and case ignored).
ParkingSession? openSessionIn(List<ParkingSession> sessions, String plate) {
  final normalized = plate.replaceAll(RegExp(r'\s'), '').toUpperCase();
  if (normalized.isEmpty) {
    return null;
  }
  for (final session in sessions) {
    if (session.plate.toUpperCase() == normalized) {
      return session;
    }
  }
  return null;
}

/// Default "mark exit" navigation: opens check-out resolved to [plate].
void markExit(BuildContext context, String plate) =>
    context.push('/check-out?scan=${Uri.encodeQueryComponent(plate)}');

/// Opens check-out for an open session (injectable for widget tests).
typedef MarkExitCallback = void Function(BuildContext context, String plate);

/// A captured photo plus its bytes, decoded once for the thumbnail.
class CheckInPhoto {
  const CheckInPhoto(this.file, this.bytes);

  final XFile file;
  final Uint8List bytes;
}

/// Web and desktop platforms (keyboard first); touch devices keep the
/// keyboard closed until the operator taps a field.
bool get isDesktopLike =>
    kIsWeb ||
    switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      _ => false,
    };
