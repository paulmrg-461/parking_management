import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/dialog_header.dart';
import '../application/auth_cubit.dart';

/// Signs out, asking first when the signed-in user still has offline changes
/// waiting to sync: once signed out they only replay when THIS user signs in
/// again (another user's session never sends them).
///
/// Returns `false` when the operator cancelled.
Future<bool> confirmLogout(BuildContext context) async {
  final auth = context.read<AuthCubit>();
  final pending = await auth.pendingSyncCount();
  if (pending > 0) {
    if (!context.mounted || !await _confirm(context, pending)) {
      return false;
    }
  }
  await auth.logout();
  return true;
}

Future<bool> _confirm(BuildContext context, int pending) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const Key('logout_pending_sync'),
      title: DialogHeader(
        icon: Icons.cloud_upload_outlined,
        title: l10n.syncSheetTitle,
      ),
      content: Text(l10n.syncPendingTooltip(pending)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
        ),
        FilledButton(
          key: const Key('logout_pending_sync_confirm'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, Layout.primaryAction),
          ),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.lockLogout),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
