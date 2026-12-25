import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tokens.dart';
import 'dialog_header.dart';

/// Tells that an earlier attempt had been saved although its answer was lost:
/// [lines] say what is stored, and that nothing changed since then was. With
/// an [actionLabel] it offers to open it.
class AlreadyStoredDialog extends StatelessWidget {
  const AlreadyStoredDialog({
    super.key,
    required this.title,
    required this.lines,
    this.actionLabel,
  });

  final String title;
  final List<String> lines;
  final String? actionLabel;

  /// `true` when the action was chosen.
  static Future<bool> show(
    BuildContext context,
    AlreadyStoredDialog dialog,
  ) async =>
      await showDialog<bool>(context: context, builder: (_) => dialog) ?? false;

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
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.actionClose),
        ),
        if (actionLabel case final label?)
          FilledButton(
            key: const Key('already_stored_open'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(label),
          ),
      ],
    );
  }
}
