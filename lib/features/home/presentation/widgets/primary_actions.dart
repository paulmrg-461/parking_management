import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';

/// The two operator actions: large, color-coded and always above the KPIs so
/// the main job is the first thing on screen.
class PrimaryActions extends StatelessWidget {
  const PrimaryActions({
    super.key,
    required this.onEntry,
    required this.onExit,
  });

  final VoidCallback onEntry;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _BigAction(
              icon: Icons.login_rounded,
              label: l10n.navCheckIn,
              hint: l10n.homeEntryHint,
              onPressed: onEntry,
              primary: true,
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: _BigAction(
              icon: Icons.logout_rounded,
              label: l10n.navCheckOut,
              hint: l10n.homeExitHint,
              onPressed: onExit,
              primary: false,
            ),
          ),
        ],
      ),
    );
  }
}

class _BigAction extends StatelessWidget {
  const _BigAction({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onPressed,
    required this.primary,
  });

  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback onPressed;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final radius = BorderRadius.circular(Radii.lg);
    final surface = dark
        ? scheme.surfaceContainerLow
        : scheme.surfaceContainerLowest;
    final foreground = primary ? scheme.onPrimary : scheme.onSurface;
    final muted = primary
        ? scheme.onPrimary.withValues(alpha: 0.86)
        : scheme.onSurfaceVariant;
    final gradient = primary
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primary,
              Color.lerp(scheme.primary, scheme.scrim, 0.22)!,
            ],
          )
        : null;
    return Semantics(
      button: true,
      label: '$label. $hint',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: (primary ? scheme.primary : scheme.shadow).withValues(
                alpha: primary ? 0.24 : 0.06,
              ),
              blurRadius: primary ? 18 : 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              gradient: gradient,
              color: primary ? null : surface,
              borderRadius: radius,
              border: primary
                  ? null
                  : Border.all(color: scheme.outlineVariant),
            ),
            child: InkWell(
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: Layout.iconTile,
                          height: Layout.iconTile,
                          decoration: BoxDecoration(
                            color: primary
                                ? scheme.onPrimary.withValues(alpha: 0.16)
                                : scheme.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            icon,
                            size: 22,
                            color: primary
                                ? scheme.onPrimary
                                : scheme.onPrimaryContainer,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 20,
                          color: muted,
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: Space.xxs),
                    Text(
                      hint,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
