import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'centered_scrollable.dart';

/// Friendly "nothing here yet" placeholder, scrollable so a surrounding
/// RefreshIndicator still works. The optional [title] gives the state a clear
/// headline ("Sin resultados") above the guidance [message]; [action] is the
/// explicit next step required by the design system.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.title,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  final String message;
  final String? title;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) =>
      CenteredScrollable(children: content(context));

  /// The placeholder without its own scroll, for a page that has one.
  List<Widget> content(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return [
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
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.12),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Icon(
          icon,
          size: Space.xl + Space.xs,
          color: scheme.onPrimaryContainer,
        ),
      ),
      const SizedBox(height: Space.md),
      if (title case final title?)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.xs),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      Text(
        message,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      if (action != null) ...[
        const SizedBox(height: Space.md),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Layout.minTouch),
          child: action,
        ),
      ],
    ];
  }
}
