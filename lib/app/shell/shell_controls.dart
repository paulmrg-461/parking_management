import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n.dart';
import '../../core/qr/qr_decoder.dart';
import '../../core/qr/qr_scan_page.dart';
import '../../core/widgets/submission_feedback.dart';
import '../../features/notifications/application/notifications_cubit.dart';
import '../../features/plate_scanning/domain/repositories/plate_image_capture.dart';
import '../di/injection.dart';
import 'app_destinations.dart';

class ScanQrFab extends StatelessWidget {
  const ScanQrFab({super.key});

  @override
  Widget build(BuildContext context) {
    final capture = serviceLocator.isRegistered<PlateImageCapture>()
        ? serviceLocator<PlateImageCapture>()
        : null;
    final decoder = serviceLocator.isRegistered<QrDecoder>()
        ? serviceLocator<QrDecoder>()
        : null;
    if (kIsWeb && (capture == null || decoder == null)) {
      return const SizedBox.shrink();
    }
    return FloatingActionButton(
      tooltip: context.l10n.scanExitTooltip,
      onPressed: () => unawaited(_scan(context, capture, decoder)),
      child: const Icon(Icons.qr_code_scanner),
    );
  }

  Future<void> _scan(
    BuildContext context,
    PlateImageCapture? capture,
    QrDecoder? decoder,
  ) async {
    String? payload;
    try {
      if (!kIsWeb) {
        payload = await scanQrWithCamera(context);
      } else if (capture != null && decoder != null) {
        final file = await capture.capture();
        if (file != null) {
          payload = await decoder.decode(await file.readAsBytes());
        }
      }
    } catch (_) {
      payload = null;
    }
    if (!context.mounted) {
      return;
    }
    final plate = payload == null ? null : plateFromQrPayload(payload);
    if (plate == null) {
      if (payload != null) {
        showInfoSnack(context, context.l10n.checkOutQrUnreadable);
      }
      return;
    }
    context.go('/check-out?scan=$plate');
  }
}

/// Adds the unread badge to the notifications destination.
class NavIcon extends StatelessWidget {
  const NavIcon({super.key, required this.destination, required this.icon});

  final AppDestination destination;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    if (destination.path != '/notifications') {
      return Icon(icon);
    }
    final unread = context.select<NotificationsCubit, int>(
      (cubit) => cubit.state.unreadCount,
    );
    return Badge(
      isLabelVisible: unread > 0,
      label: Text('$unread'),
      child: Semantics(
        value: unread > 0 ? context.l10n.shellUnreadSemantics(unread) : null,
        child: Icon(icon),
      ),
    );
  }
}
