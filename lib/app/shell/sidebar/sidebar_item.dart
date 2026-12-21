import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/tokens.dart';

import '../app_destinations.dart';
import 'sidebar_header.dart';

class SidebarItem extends StatelessWidget {
  const SidebarItem({
    super.key,
    required this.destination,
    required this.collapsed,
    required this.selected,
    required this.onTap,
    this.dense = false,
  });

  final AppDestination destination;
  final bool collapsed;
  final bool selected;
  final VoidCallback onTap;

  /// Nested management rows use a slightly tighter type scale.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = destination.label(l10n);
    final foreground = selected
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;
    final radius = BorderRadius.circular(Radii.md);

    final row = Semantics(
      selected: selected,
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: selected
              ? BorderSide(color: scheme.primary.withValues(alpha: 0.18))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : null,
            borderRadius: radius,
          ),
          child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Layout.minTouch),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: Motion.short,
                  width: selected ? 3 : 0,
                  height: 22,
                  margin: EdgeInsets.only(
                    left: collapsed ? 0 : Space.xs,
                    right: collapsed ? 0 : Space.sm,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? scheme.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: collapsed ? 0 : Space.sm,
                      vertical: Space.sm,
                    ),
                    child: Row(
                      mainAxisAlignment: collapsed
                          ? MainAxisAlignment.center
                          : MainAxisAlignment.start,
                      children: [
                        Icon(
                          selected
                              ? destination.selectedIcon
                              : destination.icon,
                          size: dense ? 20 : 21,
                          color: foreground,
                        ),
                        if (!collapsed) ...[
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  (dense
                                          ? theme.textTheme.bodyMedium
                                          : theme.textTheme.labelLarge)
                                      ?.copyWith(
                                        color: foreground,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: collapsed ? Tooltip(message: label, child: row) : row,
    );
  }
}

/// Collapsible "Gestión" section: a header with a rotating chevron and the
/// management destinations indented under a guide line.
class ManagementSection extends StatelessWidget {
  const ManagementSection({
    super.key,
    required this.label,
    required this.open,
    required this.count,
    required this.hasActive,
    required this.onTap,
    required this.children,
  });

  final String label;
  final bool open;
  final int count;

  /// A management page is current while the section is collapsed.
  final bool hasActive;
  final VoidCallback onTap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: open,
          label: label,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.md),
            child: InkWell(
              key: const Key('sidebar_management_toggle'),
              borderRadius: BorderRadius.circular(Radii.md),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Layout.minTouch),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                  child: Row(
                    children: [
                      Icon(
                        Icons.space_dashboard_outlined,
                        size: 21,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.xs,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(Radii.pill),
                        ),
                        child: Text(
                          '$count',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (hasActive && !open) ...[
                        const SizedBox(width: Space.xs),
                        StatusDot(color: scheme.primary),
                      ],
                      const SizedBox(width: Space.xs),
                      AnimatedRotation(
                        turns: open ? 0 : -0.25,
                        duration: Motion.short,
                        child: Icon(
                          Icons.expand_more,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: Motion.short,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open
              ? Column(children: children)
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
