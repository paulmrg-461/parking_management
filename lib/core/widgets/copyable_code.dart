import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_icon_button.dart';

/// A short code shown large, with a copy button. Used by the booking
/// confirmation and any other screen that hands the customer a code to keep.
///
/// The strings are passed in (the caller localizes them), so the widget stays
/// free of feature-specific labels.
class CopyableCode extends StatelessWidget {
  const CopyableCode({
    super.key,
    required this.code,
    required this.text,
    required this.label,
    required this.copyTooltip,
    required this.copiedMessage,
    this.valueKey,
    this.buttonKey,
  });

  /// What goes to the clipboard (no formatting).
  final String code;

  /// What is painted (`#123`).
  final String text;

  /// Small caption above the value.
  final String label;
  final String copyTooltip;
  final String copiedMessage;
  final Key? valueKey;
  final Key? buttonKey;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: code));
    messenger.showSnackBar(SnackBar(content: Text(copiedMessage)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            label: '$label $text',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelMedium),
                Text(
                  text,
                  key: valueKey,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
        AppIconButton(
          key: buttonKey,
          icon: Icons.copy_outlined,
          tooltip: copyTooltip,
          variant: AppIconButtonVariant.filledTonal,
          onPressed: () => _copy(context),
        ),
      ],
    );
  }
}
