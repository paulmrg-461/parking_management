import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tokens.dart';
import 'dialog_header.dart';

/// What the user chose in an [AlreadyStoredDialog].
enum AlreadyStoredChoice { close, open, receipt }

/// Tells that an earlier attempt had been saved although its answer was lost:
/// [lines] say what is stored, and that nothing changed since then was. With
/// an [actionLabel] it offers to open it, and with a [receiptLabel] its receipt.
class AlreadyStoredDialog extends StatelessWidget {
  const AlreadyStoredDialog({
    super.key,
    required this.title,
    required this.lines,
    this.actionLabel,
    this.receiptLabel,
  });

  final String title;
  final List<String> lines;
  final String? actionLabel;
  final String? receiptLabel;

  static Future<AlreadyStoredChoice> show(
    BuildContext context,
    AlreadyStoredDialog dialog,
  ) async =>
      await showDialog<AlreadyStoredChoice>(
        context: context,
        builder: (_) => dialog,
      ) ??
      AlreadyStoredChoice.close;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final bold = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(fontWeight: FontWeight.w700);
    return AlertDialog(
      scrollable: true,
      title: DialogHeader(icon: Icons.inventory_outlined, title: title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Text(line),
            ),
          const SizedBox(height: Space.xs),
          Text(l10n.alreadyStoredChangesLost, style: bold),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionClose),
        ),
        if (receiptLabel case final label?)
          TextButton(
            key: const Key('already_stored_receipt'),
            onPressed: () =>
                Navigator.of(context).pop(AlreadyStoredChoice.receipt),
            child: Text(label),
          ),
        if (actionLabel case final label?)
          FilledButton(
            key: const Key('already_stored_open'),
            onPressed: () =>
                Navigator.of(context).pop(AlreadyStoredChoice.open),
            child: Text(label),
          ),
      ],
    );
  }
}
