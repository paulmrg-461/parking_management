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
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: scheme.error.withValues(alpha: 0.25),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.error_outline,
              color: scheme.onErrorContainer,
              size: Layout.navIcon,
            ),
            const SizedBox(width: Space.sm),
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
