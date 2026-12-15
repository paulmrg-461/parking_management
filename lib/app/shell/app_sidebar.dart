import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n.dart';
import '../../core/storage/key_value_store.dart';
import '../../core/theme/status_colors.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/sync_badge.dart';
import '../../features/auth/application/auth_cubit.dart';
import '../../features/auth/presentation/logout_guard.dart';
import '../../features/auth/domain/entities/auth_session.dart';
import '../../features/auth/domain/entities/user.dart';
import '../../features/lots/application/lots_cubit.dart';
import '../../features/lots/presentation/lot_switcher.dart';
import '../../features/settings/application/branding_cubit.dart';
import '../di/injection.dart';
import 'app_destinations.dart';
import 'sidebar/sidebar_footer.dart';
import 'sidebar/sidebar_header.dart';
import 'sidebar/sidebar_item.dart';

/// Web-style side navigation: brand, role-filtered destinations in groups and
/// a footer with the active site and the signed-in user. It collapses to
/// icons (state persisted per device) to give the content more room.
class AppSidebar extends StatefulWidget {
  const AppSidebar({super.key, required this.user, required this.location});

  final User user;
  final String location;

  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  static const _box = 'preferences';
  static const _key = 'sidebar_collapsed';
  static const _managementKey = 'sidebar_management_open';

  bool _collapsed = false;
  bool _managementOpen = true;

  @override
  void initState() {
    super.initState();
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return;
    }
    final stored = serviceLocator<KeyValueStore>().get(_box, _key);
    if (stored == true) {
      _collapsed = true;
    }
    final open = serviceLocator<KeyValueStore>().get(_box, _managementKey);
    if (open is bool) {
      _managementOpen = open;
    }
  }

  Future<void> _remember(String key, bool value) async {
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return;
    }
    try {
      await serviceLocator<KeyValueStore>().put(_box, key, value);
    } catch (_) {
      // A layout preference is not worth an error dialog.
    }
  }

  Future<void> _toggleManagement() async {
    setState(() => _managementOpen = !_managementOpen);
    await _remember(_managementKey, _managementOpen);
  }

  Future<void> _toggle() async {
    setState(() => _collapsed = !_collapsed);
    await _remember(_key, _collapsed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final all = destinationsFor(widget.user);
    final primary = destinationsFor(widget.user, management: false);
    final primaryPaths = {for (final destination in primary) destination.path};
    final management = [
      for (final destination in all)
        if (!primaryPaths.contains(destination.path)) destination,
    ];

    return AnimatedContainer(
      duration: Motion.short,
      curve: Curves.easeOutCubic,
      clipBehavior: Clip.hardEdge,
      width: _collapsed ? Layout.sidebarCollapsed : Layout.sidebar,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scheme.surfaceContainerLow, scheme.surface],
        ),
        border: Border(
          right: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          children: [
            _header(context),
            Divider(
              height: 1,
              indent: _collapsed ? Space.sm : Space.md,
              endIndent: _collapsed ? Space.sm : Space.md,
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: Space.xs),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) =>
                    constraints.maxHeight < 560
                    ? _scrollableBody(context, l10n, primary, management)
                    : _pinnedBody(context, l10n, primary, management),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Regular heights: navigation scrolls while the footer stays pinned.
  Widget _pinnedBody(
    BuildContext context,
    AppLocalizations l10n,
    List<AppDestination> primary,
    List<AppDestination> management,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.symmetric(
              horizontal: _collapsed ? Space.xs : Space.sm,
            ),
            children: [
              ..._group(context, l10n.navGroupOperation, primary),
              ..._managementItems(context, l10n, management),
              const SizedBox(height: Space.md),
            ],
          ),
        ),
        Divider(
          height: 1,
          color: scheme.outlineVariant.withValues(alpha: 0.5),
        ),
        _footer(context),
      ],
    );
  }

  /// Very short windows: navigation and footer scroll as one column so the
  /// user, theme and logout controls always stay reachable.
  Widget _scrollableBody(
    BuildContext context,
    AppLocalizations l10n,
    List<AppDestination> primary,
    List<AppDestination> management,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      key: const Key('sidebar_scroll'),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: _collapsed ? Space.xs : Space.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._group(context, l10n.navGroupOperation, primary),
                ..._managementItems(context, l10n, management),
                const SizedBox(height: Space.md),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.5),
          ),
          _footer(context),
        ],
      ),
    );
  }

  List<Widget> _managementItems(
    BuildContext context,
    AppLocalizations l10n,
    List<AppDestination> management,
  ) {
    if (management.isEmpty) {
      return const [];
    }
    if (_collapsed) {
      return [
        const Divider(height: Space.lg, indent: Space.sm, endIndent: Space.sm),
        ..._groupItems(context, management),
      ];
    }
    return [
      const SizedBox(height: Space.sm),
      ManagementSection(
        label: l10n.navGroupManagement,
        open: _managementOpen,
        count: management.length,
        hasActive: management.any(
          (destination) => destination.matches(widget.location),
        ),
        onTap: _toggleManagement,
        children: _accordionItems(context, management),
      ),
    ];
  }

  Widget _header(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final session = _session(context);
    final roleLabel = session == null
        ? null
        : widget.user.role == UserRole.admin
        ? l10n.roleAdmin
        : l10n.roleOperator;
    final toggle = CollapseButton(
      collapsed: _collapsed,
      tooltip: _collapsed ? l10n.sidebarExpand : l10n.sidebarCollapse,
      onPressed: _toggle,
    );

    if (_collapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: Column(
          children: [
            const BrandMark(size: 38),
            const SizedBox(height: Space.sm),
            const SyncBadge(),
            toggle,
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.md,
        Space.xs,
        Space.md,
      ),
      child: Row(
        children: [
          const BrandMark(size: 40),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.1,
                  ),
                ),
                if (roleLabel != null) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      StatusDot(
                        color: widget.user.role == UserRole.admin
                            ? scheme.primary
                            : StatusColors.of(context).success,
                      ),
                      const SizedBox(width: Space.xs),
                      Flexible(
                        child: Text(
                          roleLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SyncBadge(),
          toggle,
        ],
      ),
    );
  }

  String _title(BuildContext context) {
    try {
      return context.select<BrandingCubit, String>(
        (cubit) => cubit.state.titleFor(context.l10n),
      );
    } on ProviderNotFoundException {
      return context.l10n.appTitle;
    }
  }

  AuthSession? _session(BuildContext context) {
    try {
      return context.select<AuthCubit, AuthSession?>(
        (cubit) => switch (cubit.state) {
          AuthAuthenticated(:final session) => session,
          _ => null,
        },
      );
    } on ProviderNotFoundException {
      return null;
    }
  }

  List<Widget> _group(
    BuildContext context,
    String label,
    List<AppDestination> destinations,
  ) {
    if (destinations.isEmpty) {
      return const [];
    }
    return [
      if (!_collapsed) _groupLabel(context, label),
      ..._groupItems(context, destinations),
    ];
  }

  Widget _groupLabel(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.sm, Space.md, Space.sm, Space.sm),
    child: Text(
      label.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        letterSpacing: 1.4,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  List<Widget> _accordionItems(
    BuildContext context,
    List<AppDestination> destinations,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return [
      Padding(
        padding: const EdgeInsets.only(left: Space.sm, bottom: Space.xs),
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.7),
                width: 1.5,
              ),
            ),
          ),
          padding: const EdgeInsets.only(left: Space.sm),
          child: Column(
            children: [
              for (final destination in destinations)
                SidebarItem(
                  key: ValueKey('sidebar_item_${destination.path}'),
                  destination: destination,
                  collapsed: false,
                  dense: true,
                  selected: destination.matches(widget.location),
                  onTap: () => context.go(destination.path),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _groupItems(
    BuildContext context,
    List<AppDestination> destinations,
  ) => [
    for (final destination in destinations)
      SidebarItem(
        key: ValueKey('sidebar_item_${destination.path}'),
        destination: destination,
        collapsed: _collapsed,
        selected: destination.matches(widget.location),
        onTap: () => context.go(destination.path),
      ),
  ];

  Widget _footer(BuildContext context) {
    final l10n = context.l10n;
    final session = _session(context);
    final lots = _lots(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        _collapsed ? Space.xs : Space.sm,
        Space.sm,
        _collapsed ? Space.xs : Space.sm,
        Space.sm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FooterLinks(collapsed: _collapsed),
          if (lots != null && lots.canSwitch && lots.active != null) ...[
            SiteCard(
              collapsed: _collapsed,
              name: lots.active!.name,
              tooltip: l10n.lotSwitchTooltip(lots.active!.name),
              onTap: () => showLotSwitcher(context, lots.lots, lots.active!),
            ),
          ],
          if (!_collapsed)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                l10n.aboutMadeBy,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (session != null) ...[
            if (lots != null && lots.canSwitch && lots.active != null)
              const SizedBox(height: Space.sm),
            UserCard(
              collapsed: _collapsed,
              displayName: session.user.displayName,
              roleLabel: widget.user.role == UserRole.admin
                  ? l10n.roleAdmin
                  : l10n.roleOperator,
              initials: _initials(session.user.displayName),
              onLogout: () => confirmLogout(context),
            ),
          ],
        ],
      ),
    );
  }

  LotsLoaded? _lots(BuildContext context) {
    try {
      return context.select<LotsCubit, LotsLoaded?>(
        (cubit) => cubit.state is LotsLoaded ? cubit.state as LotsLoaded : null,
      );
    } on ProviderNotFoundException {
      return null;
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) {
      return '?';
    }
    final first = parts.first.substring(0, 1);
    final second = parts.length > 1 && parts[1].isNotEmpty
        ? parts[1].substring(0, 1)
        : '';
    return '$first$second'.toUpperCase();
  }
}
