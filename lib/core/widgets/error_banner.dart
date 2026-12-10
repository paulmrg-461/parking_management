import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// A rejection that has no field of its own. A live region, so a screen reader
/// announces it when the server refuses the form instead of staying silent.
///
/// Use it for a message that appears next to a form; for a whole screen that
/// failed to load use `ErrorState` instead.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(Space.sm),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(Radii.sm),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: Space.md + Space.xs,
            ),
            const SizedBox(width: Space.xs),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
