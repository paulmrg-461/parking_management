import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theme/tokens.dart';
import 'centered_scrollable.dart';

/// Load error with a retry button; the message is announced (live region).
/// The title separates "what happened" from "what to do"; the raw exception
/// text never reaches this widget (the cubit maps it to a localized message).
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.message,
    required this.onRetry,
    this.title,
  }) : compact = false;

  /// Card-sized variant: no big icon, `Space.md` padding, message and retry
  /// on one column. For a whole page use the default constructor.
  const ErrorState.compact({
    super.key,
    required this.message,
    required this.onRetry,
    this.title,
  }) : compact = true;

  final String message;
  final VoidCallback onRetry;
  final String? title;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (compact) {
      return Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: scheme.errorContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: scheme.error.withValues(alpha: 0.18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title case final title?)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.xs),
                child: Text(title, style: theme.textTheme.titleMedium),
              ),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: Space.xs),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.actionRetry),
            ),
          ],
        ),
      );
    }
    return CenteredScrollable(
      children: [
        Container(
          width: Space.xxl + Space.xl,
          height: Space.xxl + Space.xl,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.errorContainer,
                Color.lerp(
                  scheme.errorContainer,
                  scheme.surfaceContainerHigh,
                  0.4,
                )!,
              ],
            ),
            border: Border.all(
              color: scheme.error.withValues(alpha: 0.14),
            ),
            boxShadow: [
              BoxShadow(
                color: scheme.error.withValues(alpha: 0.1),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(
            Icons.cloud_off_outlined,
            size: Space.xl + Space.xs,
            color: scheme.onErrorContainer,
          ),
        ),
        const SizedBox(height: Space.md),
        Text(
          title ?? context.l10n.errorTitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Space.xs),
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: Space.md),
        FilledButton.tonalIcon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: Text(context.l10n.actionRetry),
        ),
      ],
    );
  }
}
