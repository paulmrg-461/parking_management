import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/centered_scrollable.dart';

class FeedbackThanks extends StatelessWidget {
  const FeedbackThanks({
    super.key,
    required this.title,
    required this.message,
    this.rating,
  });

  final String title;
  final String message;
  final int? rating;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);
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
                status.success.withValues(alpha: 0.2),
                status.success.withValues(alpha: 0.08),
              ],
            ),
            border: Border.all(color: status.success.withValues(alpha: 0.35)),
            boxShadow: [
              BoxShadow(
                color: status.success.withValues(alpha: 0.14),
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Icon(
            Icons.check_rounded,
            size: Space.xl + Space.xs,
            color: status.success,
          ),
        ),
        const SizedBox(height: Space.md),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (rating != null) ...[
          const SizedBox(height: Space.md),
          Semantics(
            label: l10n.feedbackStarLabel(rating!),
            child: ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var value = 1; value <= 5; value++)
                    Icon(
                      value <= rating!
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: value <= rating! ? status.warning : scheme.outline,
                      size: 30,
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: Space.lg),
        Text(
          l10n.feedbackCloseHint,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class FeedbackNotice extends StatelessWidget {
  const FeedbackNotice({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.lotName,
  });

  final IconData icon;
  final String title;
  final String message;
  final String lotName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                scheme.primaryContainer,
                Color.lerp(
                  scheme.primaryContainer,
                  scheme.secondaryContainer,
                  0.55,
                )!,
              ],
            ),
            border: Border.all(
              color: scheme.primary.withValues(alpha: 0.14),
            ),
          ),
          child: Icon(
            icon,
            size: Space.xl + Space.xs,
            color: scheme.onPrimaryContainer,
          ),
        ),
        const SizedBox(height: Space.md),
        if (lotName.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.xs),
            child: Text(
              lotName,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
