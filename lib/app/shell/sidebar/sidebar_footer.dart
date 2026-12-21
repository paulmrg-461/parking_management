import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/status_colors.dart';
import '../../../core/theme/tokens.dart';

import 'package:go_router/go_router.dart';

import '../../../features/emergency/presentation/emergency_dialog.dart';
import '../../router/route_access.dart';

/// Two footer links replace the old icon row: Ajustes (language, appearance,
/// auto-lock, help) and Acerca de (developers).
class FooterLinks extends StatelessWidget {
  const FooterLinks({super.key, required this.collapsed});

  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    if (collapsed) {
      return Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Column(
          children: [
            IconButton(
              tooltip: l10n.emergencyTitle,
              onPressed: () => showEmergencyDialog(context),
              style: IconButton.styleFrom(
                foregroundColor: scheme.onErrorContainer,
                backgroundColor: scheme.errorContainer,
              ),
              icon: const Icon(Icons.local_police_outlined),
            ),
            IconButton(
              tooltip: l10n.preferencesTitle,
              onPressed: () => context.go(preferencesPath),
              icon: const Icon(Icons.settings_outlined),
            ),
            IconButton(
              tooltip: l10n.aboutTitle,
              onPressed: () => context.go(aboutPath),
              icon: const Icon(Icons.info_outline),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        FooterLink(
          icon: Icons.local_police_outlined,
          label: l10n.emergencyTitle,
          color: scheme.onErrorContainer,
          background: scheme.errorContainer,
          trailing: Icon(Icons.call, size: 18, color: scheme.onErrorContainer),
          onTap: () => showEmergencyDialog(context),
        ),
        const SizedBox(height: Space.xs),
        FooterLink(
          icon: Icons.settings_outlined,
          label: l10n.preferencesTitle,
          onTap: () => context.go(preferencesPath),
        ),
        FooterLink(
          icon: Icons.info_outline,
          label: l10n.aboutTitle,
          onTap: () => context.go(aboutPath),
        ),
        const SizedBox(height: Space.xs),
      ],
    );
  }
}

class FooterLink extends StatelessWidget {
  const FooterLink({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.background,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  final Color? background;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: background ?? Colors.transparent,
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Layout.minTouch),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color ?? scheme.onSurfaceVariant),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: color,
                      fontWeight: color == null ? null : FontWeight.w700,
                    ),
                  ),
                ),
                trailing ??
                    Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: color ?? scheme.onSurfaceVariant,
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Active-site pill in the footer (becomes a tooltip-only icon when collapsed).
class SiteCard extends StatelessWidget {
  const SiteCard({
    super.key,
    required this.collapsed,
    required this.name,
    required this.tooltip,
    required this.onTap,
  });

  final bool collapsed;
  final String name;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    if (collapsed) {
      return Tooltip(
        message: tooltip,
        child: IconButton(
          onPressed: onTap,
          icon: Icon(Icons.location_on_outlined, color: scheme.primary),
          style: IconButton.styleFrom(
            minimumSize: const Size(Layout.minTouch, Layout.minTouch),
          ),
        ),
      );
    }
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.sm,
            vertical: Space.sm,
          ),
          child: Row(
            children: [
              Container(
                width: Layout.avatar,
                height: Layout.avatar,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(Radii.sm),
                ),
                child: Icon(
                  Icons.location_on_outlined,
                  size: 17,
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.lotLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.unfold_more, size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Signed-in user card with the session actions, mirroring a web app's
/// profile block. Collapsed it keeps only the avatar and the logout button.
class UserCard extends StatelessWidget {
  const UserCard({
    super.key,
    required this.collapsed,
    required this.displayName,
    required this.roleLabel,
    required this.initials,
    required this.onLogout,
  });

  final bool collapsed;
  final String displayName;
  final String roleLabel;
  final String initials;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final avatar = Stack(
      clipBehavior: Clip.none,
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: scheme.primary,
          child: Text(
            initials,
            style: theme.textTheme.labelLarge?.copyWith(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: StatusColors.of(context).success,
              shape: BoxShape.circle,
              border: Border.all(color: scheme.surfaceContainerHigh, width: 2),
            ),
          ),
        ),
      ],
    );
    final logout = IconButton(
      tooltip: l10n.actionLogout,
      onPressed: onLogout,
      visualDensity: VisualDensity.compact,
      style: IconButton.styleFrom(
        minimumSize: const Size(Layout.minTouch, Layout.minTouch),
        foregroundColor: scheme.onSurfaceVariant,
      ),
      icon: const Icon(Icons.logout, size: 19),
    );

    if (collapsed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Tooltip(message: '$displayName · $roleLabel', child: avatar),
          const SizedBox(height: 2),
          logout,
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.sm,
        Space.sm,
        Space.xs,
        Space.sm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  roleLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          logout,
        ],
      ),
    );
  }
}
