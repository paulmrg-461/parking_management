import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/shell/app_destinations.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/sync_badge.dart';
import '../../auth/application/auth_cubit.dart';
import '../../bay_sensors/application/bay_occupancy_cubit.dart';
import '../../bay_sensors/presentation/widgets/bay_alerts_card.dart';
import '../../auth/domain/entities/auth_session.dart';
import '../../lots/presentation/lot_switcher.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../settings/application/branding_cubit.dart';
import '../application/dashboard_cubit.dart';
import 'widgets/dashboard_widgets.dart';
import '../../emergency/presentation/emergency_action.dart';
import 'widgets/slot_board_card.dart';
import '../../lots/presentation/lot_role_context.dart';

/// Dashboard at `/`: greeting, current occupancy and the two primary
/// operator actions (Entrada / Salida). Admins also get management
/// shortcuts (the rail / menu drawer stays the main way in).
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  void initState() {
    super.initState();
    unawaited(context.read<DashboardCubit>().load());
    try {
      unawaited(context.read<BayOccupancyCubit>().load());
    } on ProviderNotFoundException {
      // Isolated tests: the board simply draws no sensor dots.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          // Wide screens already show the brand in the sidebar header.
          MediaQuery.sizeOf(context).width >= Layout.railBreakpoint
              ? l10n.navHome
              : context.select<BrandingCubit, String>(
                  (c) => c.state.titleFor(l10n),
                ),
        ),
        actions: const [NotificationBell(), EmergencyAction(), SyncBadge()],
      ),
      body: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) => switch (state) {
          AuthAuthenticated(:final session) => _Dashboard(session: session),
          _ => Center(
            child: CircularProgressIndicator(semanticsLabel: l10n.loading),
          ),
        },
      ),
    );
  }
}

/// Width of the "inside" side panel on wide screens (see `Layout`).
const _sidePanelWidth = Layout.sidePanel;

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.session});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = session.user;
    final management = destinationsFor(user)
        .where(managementDestinations.contains)
        .toList();
    final split = MediaQuery.sizeOf(context).width >= Layout.homeSplit;
    final stale = context.select<DashboardCubit, DateTime?>(
      (cubit) => switch (cubit.state) {
        DashboardLoaded(:final cachedAt) => cachedAt,
        _ => null,
      },
    );
    final list = RefreshIndicator(
      onRefresh: context.read<DashboardCubit>().load,
      child: ListView(
        padding: const EdgeInsets.all(Space.md),
        children: [
          Greeting(
            name: user.displayName,
            role: context.watchLotAdmin() ? l10n.roleAdmin : l10n.roleOperator,
          ),
          const SizedBox(height: Space.sm),
          // Wide screens carry the site switcher in the sidebar footer.
          if (MediaQuery.sizeOf(context).width < Layout.railBreakpoint) ...[
            const LotSwitcher(),
            const SizedBox(height: Space.md),
          ] else
            const SizedBox(height: Space.lg),
          PrimaryActions(
            onEntry: () => context.go('/check-in'),
            onExit: () => context.go('/check-out'),
          ),
          const SizedBox(height: Space.lg),
          SectionHeader(
            icon: Icons.bolt_outlined,
            title: l10n.homeQuickActions,
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              Expanded(
                child: _QuickAction(
                  icon: Icons.history,
                  label: l10n.navRecords,
                  onTap: () => context.go('/records'),
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: _QuickAction(
                  icon: Icons.point_of_sale,
                  label: l10n.homeShift,
                  onTap: () => context.go('/shift'),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          const SetupChecklistCard(),
          SectionHeader(
            icon: Icons.insights_outlined,
            title: l10n.homeSummary,
            subtitle: l10n.homeSummaryHint,
          ),
          const SizedBox(height: Space.sm),
          if (stale != null) ...[
            _StaleDashboardNotice(cachedAt: stale),
            const SizedBox(height: Space.sm),
          ],
          BlocBuilder<DashboardCubit, DashboardState>(
            buildWhen: (previous, current) =>
                (previous is DashboardLoading) != (current is DashboardLoading),
            builder: (context, state) => state is DashboardLoading
                ? const _SummarySkeleton()
                : const _SummaryGrid(
                    cards: [
                      OccupancyCard(),
                      CapacityCard(),
                      TodayCard(),
                      ShiftCard(),
                    ],
                  ),
          ),
          const SizedBox(height: Space.md),
          const TrendCard(),
          const SizedBox(height: Space.md),
          if (stale == null) const OccupancyForecastCard(),
          if (stale == null) ...[
            const SizedBox(height: Space.md),
            const BayAlertsCard(),
            const SizedBox(height: Space.md),
            const SlotBoardCard(),
            const SizedBox(height: Space.md),
            if (!split) const InsideCard(),
          ],
          // The sidebar already lists every management section on desktop.
          if (management.isNotEmpty &&
              MediaQuery.sizeOf(context).width < Layout.railBreakpoint) ...[
            const SizedBox(height: Space.xl),
            ManagementShortcuts(destinations: management),
          ],
        ],
      ),
    );
    if (!split) {
      return list;
    }
    if (stale != null) {
      // No live board/inside data offline: keep the KPI list full width.
      return list;
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: list),
        const SizedBox(
          width: _sidePanelWidth,
          child: Padding(
            padding: EdgeInsets.only(
              top: Space.md,
              right: Space.md,
              bottom: Space.md,
            ),
            child: SingleChildScrollView(child: InsideCard()),
          ),
        ),
      ],
    );
  }
}

/// Offline notice shown above the KPIs when they come from the device cache:
/// it names the time they were captured and offers a retry.
class _StaleDashboardNotice extends StatelessWidget {
  const _StaleDashboardNotice({required this.cachedAt});

  final DateTime cachedAt;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.sm,
        Space.xs,
        Space.xs,
        Space.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: Layout.iconTileSm,
            height: Layout.iconTileSm,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(Radii.sm),
            ),
            child: Icon(
              Icons.cloud_off_outlined,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              l10n.homeStaleData(Formatters.time(cachedAt)),
              style: theme.textTheme.bodySmall,
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size.square(Layout.minTouch),
            ),
            onPressed: context.read<DashboardCubit>().load,
            child: Text(l10n.actionRetry),
          ),
        ],
      ),
    );
  }
}

/// Placeholder with the same geometry as the four KPI cards, so the first
/// paint of the home is stable while the dashboard request is in flight.
class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton();

  @override
  Widget build(BuildContext context) => const SkeletonPulse(
    child: _SummaryGrid(
      cards: [SkeletonCard(), SkeletonCard(), SkeletonCard(), SkeletonCard()],
    ),
  );
}

/// Two KPI columns on wide content, one on phones; equal-height rows so the
/// cards line up.
class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: Space.md),
                cards[i],
              ],
            ],
          );
        }
        return Column(
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: Space.md),
                  Expanded(child: cards[1]),
                ],
              ),
            ),
            const SizedBox(height: Space.md),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: Space.md),
                  Expanded(child: cards[3]),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Compact secondary shortcut (records, shift): a tonal icon and a label on a
/// bordered surface, with a 48 dp minimum target.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Layout.minTouch),
      child: Material(
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.sm,
            ),
            child: Row(
              children: [
                Container(
                  width: Layout.iconTileSm,
                  height: Layout.iconTileSm,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: Icon(
                    icon,
                    size: Layout.navIcon,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
