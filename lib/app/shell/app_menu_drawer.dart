import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/sync_badge.dart';
import '../../features/auth/application/auth_cubit.dart';
import '../../features/auth/domain/entities/user.dart';
import '../../features/emergency/presentation/emergency_action.dart';
import '../../features/lots/application/lots_cubit.dart';
import '../../features/lots/presentation/lot_switcher.dart';
import '../../features/settings/application/branding_cubit.dart';
import '../router/route_access.dart';
import 'app_destinations.dart';
import 'sidebar/sidebar_footer.dart';
import 'sidebar/sidebar_header.dart';

/// Side menu for the phone layout: everything that does not fit in the bottom
/// tabs, grouped like the desktop sidebar (operation / management), plus the
/// active site switcher, pending-sync badge and the account actions.
class AppMenuDrawer extends StatelessWidget {
  const AppMenuDrawer({
    super.key,
    required this.role,
    required this.location,
    required this.operation,
    required this.management,
    required this.onNavigate,
    required this.onEmergency,
    required this.onLogout,
  });

  final UserRole role;
  final String location;

  /// Operator destinations that did not fit in the bottom bar.
  final List<AppDestination> operation;
  final List<AppDestination> management;
  final ValueChanged<String> onNavigate;
  final VoidCallback onEmergency;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            _DrawerHeader(role: role),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                children: [
                  const _DrawerLot(),
                  EmergencyDrawerTile(onTap: onEmergency),
                  _group(context, l10n.navGroupOperation, operation),
                  _group(context, l10n.navGroupManagement, management),
                  const Divider(),
                  _DrawerPreferences(
                    onNavigate: onNavigate,
                    onLogout: onLogout,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.md,
                      Space.xs,
                      Space.md,
                      Space.md,
                    ),
                    child: Text(
                      l10n.aboutRights,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _group(
    BuildContext context,
    String label,
    List<AppDestination> destinations,
  ) {
    if (destinations.isEmpty) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.md,
            Space.md,
            Space.xs,
          ),
          child: Semantics(
            header: true,
            child: Text(
              label.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        for (final destination in destinations) _tile(context, destination),
      ],
    );
  }

  Widget _tile(BuildContext context, AppDestination destination) {
    final selected = destination.matches(location);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      key: ValueKey('drawer_item_${destination.path}'),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      selected: selected,
      selectedColor: scheme.onPrimaryContainer,
      selectedTileColor: scheme.primaryContainer,
      leading: Icon(selected ? destination.selectedIcon : destination.icon),
      title: Text(
        destination.label(context.l10n),
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      onTap: () => onNavigate(destination.path),
    );
  }
}

class _DrawerHeader extends StatelessWidget {
  const _DrawerHeader({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final user = switch (context.watch<AuthCubit>().state) {
      AuthAuthenticated(:final session) => session.user,
      _ => null,
    };
    final roleLabel = role == UserRole.admin
        ? l10n.roleAdmin
        : l10n.roleOperator;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.md,
        Space.xs,
        Space.sm,
      ),
      child: Row(
        children: [
          const BrandMark(size: Layout.iconTile),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title(context, l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
                if (user != null)
                  Text(
                    '${user.displayName} · $roleLabel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SyncBadge(),
          IconButton(
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  String _title(BuildContext context, AppLocalizations l10n) {
    try {
      return context.select<BrandingCubit, String>(
        (cubit) => cubit.state.titleFor(l10n),
      );
    } on ProviderNotFoundException {
      return l10n.navHome;
    }
  }
}

/// Active-site card with the switcher, same as the desktop sidebar footer.
/// Hidden for members of a single site (nothing to switch).
class _DrawerLot extends StatelessWidget {
  const _DrawerLot();

  @override
  Widget build(BuildContext context) {
    final LotsLoaded? lots;
    try {
      final state = context.watch<LotsCubit>().state;
      lots = state is LotsLoaded ? state : null;
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    final active = lots?.active;
    if (lots == null || !lots.canSwitch || active == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.sm),
      child: SiteCard(
        collapsed: false,
        name: active.name,
        tooltip: context.l10n.lotSwitchTooltip(active.name),
        onTap: () => showLotSwitcher(context, lots!.lots, active),
      ),
    );
  }
}

/// Drawer footer: Ajustes (device preferences + help), Acerca de and sign-out.
class _DrawerPreferences extends StatelessWidget {
  const _DrawerPreferences({required this.onNavigate, required this.onLogout});

  final ValueChanged<String> onNavigate;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const IconTile(icon: Icons.settings_outlined),
          title: Text(l10n.preferencesTitle),
          subtitle: Text(l10n.preferencesHint),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onNavigate(preferencesPath),
        ),
        ListTile(
          leading: const IconTile(icon: Icons.help_outline),
          title: Text(l10n.helpTitle),
          subtitle: Text(l10n.helpIntro),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onNavigate(helpPath),
        ),
        ListTile(
          leading: const IconTile(icon: Icons.info_outline),
          title: Text(l10n.aboutTitle),
          subtitle: Text(l10n.aboutMadeBy),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => onNavigate(aboutPath),
        ),
        const Divider(height: 1),
        ListTile(
          key: const Key('drawer_logout'),
          leading: Container(
            width: Layout.iconTile,
            height: Layout.iconTile,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(Radii.md),
            ),
            child: Icon(
              Icons.logout,
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
          title: Text(l10n.actionLogout),
          onTap: onLogout,
        ),
      ],
    );
  }
}
