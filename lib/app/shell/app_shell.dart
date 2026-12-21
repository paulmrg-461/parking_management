import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n.dart';
import '../../core/realtime/local_activity.dart';
import '../../core/theme/tokens.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/offline_banner.dart';
import '../../core/widgets/version_banner.dart';
import '../../core/widgets/submission_feedback.dart';
import '../../features/auth/application/auth_cubit.dart';
import '../../features/auth/presentation/logout_guard.dart';
import '../../features/auth/domain/entities/user.dart';
import '../../features/home/application/dashboard_cubit.dart';
import '../../features/lots/application/lots_cubit.dart';
import '../../features/lots/presentation/lot_role_context.dart';
import '../../features/notifications/domain/entities/app_notification.dart';
import '../../features/notifications/application/notifications_cubit.dart';
import '../../features/shifts/application/shift_cubit.dart';
import '../../features/emergency/presentation/emergency_dialog.dart';
import '../../features/settings/application/branding_cubit.dart';
import 'app_destinations.dart';
import 'app_menu_drawer.dart';
import 'app_sidebar.dart';
import 'shell_controls.dart';

/// Responsive chrome around every authenticated page: the [NavigationBar]
/// below [wideBreakpoint] and a collapsible [AppSidebar] above it, with
/// destinations filtered by role. Content is capped at [maxContentWidth];
/// an [OfflineBanner] sits above it while the device is offline.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});

  static const wideBreakpoint = Layout.railBreakpoint;
  static const maxContentWidth = Layout.maxContent;

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final profile = context.select<AuthCubit, User?>(
      (cubit) => switch (cubit.state) {
        AuthAuthenticated(:final session) => session.user,
        _ => null,
      },
    );
    if (profile == null) {
      return child;
    }
    // Destinations and labels follow the role in the ACTIVE lot.
    final user = profile.withRole(
      context.watchLotAdmin() ? UserRole.admin : UserRole.operator,
    );
    final content = BlocListener<LotsCubit, LotsState>(
      listenWhen: (previous, current) =>
          previous is LotsLoaded &&
          current is LotsLoaded &&
          previous.activeId != current.activeId,
      listener: (context, state) =>
          _reloadForLot(context, admin: context.readLotAdmin()),
      child: BlocListener<NotificationsCubit, NotificationsState>(
        listenWhen: (previous, current) =>
            previous.latestArrived?.id != current.latestArrived?.id,
        listener: (context, state) {
          final notification = state.latestArrived;
          if (notification == null) {
            return;
          }
          // Another device moved a vehicle: refetch the shell summaries. The
          // acting device already refreshed locally, so the echo is harmless.
          _reloadForLot(context, admin: context.readLotAdmin());
          if (_isOwnEcho(notification)) {
            return;
          }
          showInfoSnack(context, activityMessage(context, notification));
        },
        child: Column(
          children: [
            const VersionBanner(),
            const OfflineBanner(),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  key: const Key('app-shell-content'),
                  constraints: const BoxConstraints(maxWidth: maxContentWidth),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= wideBreakpoint
          ? _WideShell(user: user, location: location, content: content)
          : _NarrowShell(user: user, location: location, content: content),
    );
  }
}

/// A realtime row for the check-in/check-out this same device just wrote is
/// already visible locally; the snackbar would be a duplicate.
bool _isOwnEcho(AppNotification notification) {
  final action = notification.data['action'];
  final sessionId = notification.data['session_id'];
  return action is String &&
      sessionId is num &&
      LocalActivity.owns(action, sessionId.toInt());
}

/// Localized text for the live activity feed; other notification types keep
/// the server body.
String activityMessage(BuildContext context, AppNotification notification) {
  final l10n = context.l10n;
  final data = notification.data;
  final actor = data['actor_name'];
  final plate = data['plate'];
  if (actor is! String || actor.isEmpty || plate is! String || plate.isEmpty) {
    return '${notification.title} · ${notification.body}';
  }
  return switch (data['action']) {
    'check_in' => l10n.activityCheckIn(actor, plate),
    'check_out' => switch (data['amount_charged']) {
      final num amount => l10n.activityCheckOut(
        actor,
        plate,
        Formatters.money(amount.toInt()),
      ),
      _ => l10n.activityCheckOutNoAmount(actor, plate),
    },
    _ => '${notification.title} · ${notification.body}',
  };
}

/// Refreshes the shell-scoped summaries after a lot switch. Providers are
/// optional so isolated tests can omit them.
void _reloadForLot(BuildContext context, {bool admin = false}) {
  try {
    unawaited(context.read<DashboardCubit>().load());
  } on ProviderNotFoundException {
    // no dashboard in this context
  }
  try {
    unawaited(context.read<ShiftCubit>().load(admin: admin));
  } on ProviderNotFoundException {
    // no shift cubit in this context
  }
  try {
    unawaited(context.read<BrandingCubit>().load());
  } on ProviderNotFoundException {
    // no branding cubit in this context
  }
}

class _WideShell extends StatelessWidget {
  const _WideShell({
    required this.user,
    required this.location,
    required this.content,
  });

  final User user;
  final String location;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          AppSidebar(user: user, location: location),
          Expanded(child: content),
        ],
      ),
      floatingActionButton: isManagementLocation(location)
          ? null
          : const ScanQrFab(),
    );
  }
}

class _NarrowShell extends StatefulWidget {
  const _NarrowShell({
    required this.user,
    required this.location,
    required this.content,
  });

  final User user;
  final String location;
  final Widget content;

  @override
  State<_NarrowShell> createState() => _NarrowShellState();
}

class _NarrowShellState extends State<_NarrowShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  static const _barCount = 4;

  List<AppDestination> get _bar =>
      destinationsFor(widget.user, management: false).take(_barCount).toList();

  /// Operator destinations that did not fit in the bottom bar.
  List<AppDestination> get _operationRest {
    final barPaths = {for (final destination in _bar) destination.path};
    return [
      for (final destination in destinationsFor(widget.user, management: false))
        if (!barPaths.contains(destination.path)) destination,
    ];
  }

  /// Management destinations (admins only), shown as their own drawer group.
  List<AppDestination> get _managementRest {
    final operationPaths = {
      for (final destination in destinationsFor(widget.user, management: false))
        destination.path,
    };
    return [
      for (final destination in destinationsFor(widget.user))
        if (!operationPaths.contains(destination.path)) destination,
    ];
  }

  void _openDrawer() => _scaffoldKey.currentState?.openDrawer();

  void _showEmergency() {
    _scaffoldKey.currentState?.closeDrawer();
    unawaited(showEmergencyDialog(context));
  }

  void _navigate(String path) {
    _scaffoldKey.currentState?.closeDrawer();
    context.go(path);
  }

  @override
  Widget build(BuildContext context) {
    final bar = _bar;
    final menuIndex = bar.length;
    final selected = bar.indexWhere((d) => d.matches(widget.location));
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      key: _scaffoldKey,
      drawer: AppMenuDrawer(
        role: widget.user.role,
        location: widget.location,
        operation: _operationRest,
        management: _managementRest,
        onNavigate: _navigate,
        onEmergency: _showEmergency,
        onLogout: () {
          _scaffoldKey.currentState?.closeDrawer();
          unawaited(confirmLogout(context));
        },
      ),
      body: widget.content,
      floatingActionButton: isManagementLocation(widget.location)
          ? null
          : const ScanQrFab(),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: selected >= 0 ? selected : menuIndex,
          onDestinationSelected: (index) {
            if (index == menuIndex) {
              _openDrawer();
              return;
            }
            context.go(bar[index].path);
          },
          destinations: [
            for (final destination in bar)
              NavigationDestination(
                icon: NavIcon(destination: destination, icon: destination.icon),
                selectedIcon: NavIcon(
                  destination: destination,
                  icon: destination.selectedIcon,
                ),
                label: destination.label(context.l10n),
              ),
            NavigationDestination(
              icon: const Icon(Icons.menu),
              label: context.l10n.navMenu,
              tooltip: context.l10n.navMenuTooltip,
            ),
          ],
        ),
      ),
    );
  }
}
