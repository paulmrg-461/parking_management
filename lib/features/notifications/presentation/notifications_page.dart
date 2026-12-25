import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/empty_state.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../application/notifications_cubit.dart';
import '../application/web_push_service.dart';
import '../domain/entities/app_notification.dart';
import 'notification_routes.dart';

/// Inbox grouped by day (today / yesterday / earlier) with an unread filter,
/// a tonal icon per notification type and an empty state that points to the
/// records page. Tapping a row marks it read and deep-links by type.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, this.onOpenRecords, this.webPush});

  /// Test seam: receives the CTA tap instead of navigating with the router.
  final VoidCallback? onOpenRecords;

  /// Browser push service injected by the router; null hides the toggle.
  final WebPushService? webPush;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  String? _type;

  @override
  Widget build(BuildContext context) {
    return BlocListener<NotificationsCubit, NotificationsState>(
      listenWhen: (previous, current) =>
          previous.actionError != current.actionError &&
          current.actionError != null,
      listener: (context, state) {
        final failure = state.actionError;
        if (failure != null) {
          showErrorSnack(context, context.l10n.failure(failure));
          context.read<NotificationsCubit>().clearActionError();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.notificationsTitle),
          actions: [
            PopupMenuButton<String?>(
              tooltip: context.l10n.notificationsFilterLabel,
              icon: const Icon(Icons.tune),
              initialValue: _type,
              onSelected: (value) => setState(() => _type = value),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: null,
                  child: Text(context.l10n.notificationsAll),
                ),
                for (final entry in [
                  ('check_in', context.l10n.notifTypeCheckIn),
                  ('check_out', context.l10n.notifTypeCheckOut),
                  ('monthly_pass', context.l10n.notifTypePassExpiring),
                  ('pass_renewal_paid', context.l10n.notifTypePassRenewalPaid),
                  ('overstay', context.l10n.notifTypeOverstay),
                  ('shift_closed', context.l10n.notifTypeShiftClosed),
                  ('exit_backdated', context.l10n.notifTypeExitBackdated),
                  (
                    'exit_free_validation',
                    context.l10n.notifTypeExitFreeValidation,
                  ),
                  ('public_reservation', context.l10n.notifTypeReservation),
                  ('waitlist', context.l10n.notifTypeWaitlist),
                  ('cash_anomaly', context.l10n.notifTypeCashAnomaly),
                  ('feedback_low', context.l10n.notifTypeFeedbackLow),
                  (
                    'fiscal_document_failed',
                    context.l10n.notifTypeFiscalFailed,
                  ),
                  (
                    'fiscal_resolution_low',
                    context.l10n.notifTypeFiscalResolutionLow,
                  ),
                  ('online_payment', context.l10n.notifTypeOnlinePayment),
                  (
                    'online_payment_review',
                    context.l10n.notifTypeOnlinePaymentReview,
                  ),
                ])
                  PopupMenuItem(value: entry.$1, child: Text(entry.$2)),
              ],
            ),
            BlocBuilder<NotificationsCubit, NotificationsState>(
              builder: (context, state) => _MarkAllButton(
                onPressed: state.unreadCount == 0
                    ? null
                    : context.read<NotificationsCubit>().markAllRead,
              ),
            ),
            const EmergencyAction(),
          ],
        ),
        body: Column(
          children: [
            WebPushToggle(service: widget.webPush),
            Expanded(
              child: BlocBuilder<NotificationsCubit, NotificationsState>(
                builder: (context, state) => switch (state.status) {
                  NotificationsStatus.initial ||
                  NotificationsStatus.loading => const SkeletonList(),
                  NotificationsStatus.failure => ErrorState(
                    message: state.error == null
                        ? context.l10n.errorUnknown
                        : context.l10n.failure(state.error!),
                    onRetry: context.read<NotificationsCubit>().load,
                  ),
                  NotificationsStatus.loaded => _Inbox(
                    state: state,
                    type: _type,
                    onClearType: () => setState(() => _type = null),
                    onOpenRecords:
                        widget.onOpenRecords ?? () => context.go('/records'),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Browser-only push switch. Rendered only when the build carries a VAPID
/// public key and the runtime can subscribe; hidden everywhere else.
class WebPushToggle extends StatefulWidget {
  const WebPushToggle({super.key, this.service});

  final WebPushService? service;

  @override
  State<WebPushToggle> createState() => _WebPushToggleState();
}

class _WebPushToggleState extends State<WebPushToggle> {
  WebPushService? _service;
  bool _enabled = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final service = widget.service;
    if (service == null || !service.supported) {
      return;
    }
    final enabled = await service.isEnabled();
    if (!mounted) {
      return;
    }
    setState(() {
      _service = service;
      _enabled = enabled;
    });
  }

  Future<void> _toggle(bool value) async {
    final service = _service;
    if (service == null || _busy) {
      return;
    }
    setState(() => _busy = true);
    if (value) {
      final granted = await service.enable();
      if (mounted) {
        setState(() {
          _enabled = granted;
          _busy = false;
        });
        if (!granted) {
          showErrorSnack(context, context.l10n.webPushDenied);
        }
      }
      return;
    }
    await service.disable();
    if (mounted) {
      setState(() {
        _enabled = false;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    if (service == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, Space.sm, Space.md, 0),
      child: Card(
        margin: EdgeInsets.zero,
        child: SwitchListTile(
          value: _enabled,
          onChanged: _busy ? null : _toggle,
          secondary: const Icon(Icons.notifications_active_outlined),
          title: Text(context.l10n.webPushTitle),
          subtitle: Text(context.l10n.webPushSubtitle),
        ),
      ),
    );
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox({
    required this.state,
    required this.type,
    required this.onClearType,
    required this.onOpenRecords,
  });

  final NotificationsState state;
  final String? type;
  final VoidCallback onClearType;
  final VoidCallback onOpenRecords;

  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  bool _unreadOnly = false;

  bool _matchesType(AppNotification item) {
    final type = widget.type;
    if (type == null) {
      return true;
    }
    if (type == 'waitlist') {
      return item.type == 'waitlist_joined' || item.type == 'waitlist_offer';
    }
    if (type == 'monthly_pass') {
      return item.type == 'monthly_pass_expiring' ||
          item.type == 'monthly_pass_renewed';
    }
    return item.type == type;
  }

  List<AppNotification> get _visible => [
    for (final item in widget.state.items)
      if (_matchesType(item) && (!_unreadOnly || !item.isRead)) item,
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (widget.state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: context.read<NotificationsCubit>().load,
        child: EmptyState(
          icon: Icons.notifications_none,
          title: l10n.notificationsEmptyTitle,
          message: l10n.notificationsEmptyHint,
          action: FilledButton.tonalIcon(
            onPressed: widget.onOpenRecords,
            icon: const Icon(Icons.history),
            label: Text(l10n.notificationsOpenRecords),
          ),
        ),
      );
    }
    final visible = _visible;
    return RefreshIndicator(
      onRefresh: context.read<NotificationsCubit>().load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.md,
          Space.sm,
          Space.md,
          Space.xl,
        ),
        children: [
          _FilterRow(
            unreadOnly: _unreadOnly,
            unreadCount: widget.state.unreadCount,
            onChanged: (value) => setState(() => _unreadOnly = value),
          ),
          const SizedBox(height: Space.md),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.xl),
              child: EmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: widget.type == null
                    ? l10n.notificationsUnreadOnly
                    : l10n.notificationsAll,
                message: widget.type == null
                    ? l10n.notificationsUnreadEmpty
                    : l10n.notificationsEmptyHint,
                action: widget.type == null
                    ? null
                    : FilledButton.tonalIcon(
                        onPressed: () {
                          widget.onClearType();
                          setState(() => _unreadOnly = false);
                        },
                        icon: const Icon(Icons.filter_alt_off_outlined),
                        label: Text(l10n.actionClearFilters),
                      ),
              ),
            )
          else
            ..._grouped(context, visible),
        ],
      ),
    );
  }

  List<Widget> _grouped(BuildContext context, List<AppNotification> items) {
    final groups = _NotificationGroup.from(items);
    return [
      for (final group in groups) ...[
        SectionHeader(
          icon: group.icon,
          title: group.label(context),
          action: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: Space.xxs,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: Text(
              '${group.items.length}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.sm),
        for (final notification in group.items)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.sm),
            child: _NotificationTile(notification: notification),
          ),
        const SizedBox(height: Space.md),
      ],
    ];
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.unreadOnly,
    required this.unreadCount,
    required this.onChanged,
  });

  final bool unreadOnly;
  final int unreadCount;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      label: l10n.notificationsFilterLabel,
      container: true,
      child: Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        children: [
          ChoiceChip(
            selected: !unreadOnly,
            showCheckmark: false,
            selectedColor: Theme.of(context).colorScheme.primaryContainer,
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            label: Text(l10n.notificationsAll),
            onSelected: (_) => onChanged(false),
          ),
          ChoiceChip(
            selected: unreadOnly,
            showCheckmark: false,
            selectedColor: Theme.of(context).colorScheme.primaryContainer,
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            avatar: unreadCount == 0
                ? null
                : CircleAvatar(
                    radius: 9,
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: Text(
                      '$unreadCount',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
            label: Text(l10n.notificationsUnreadOnly),
            onSelected: (_) => onChanged(true),
          ),
        ],
      ),
    );
  }
}

/// A day bucket: today, yesterday or everything older.
class _NotificationGroup {
  const _NotificationGroup(this.icon, this.label, this.items);

  final IconData icon;
  final String Function(BuildContext) label;
  final List<AppNotification> items;

  static List<_NotificationGroup> from(List<AppNotification> items) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final buckets = <String, List<AppNotification>>{
      'today': [],
      'yesterday': [],
      'earlier': [],
    };
    for (final item in items) {
      final local = item.createdAt.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      final key = day == today
          ? 'today'
          : day == yesterday
          ? 'yesterday'
          : 'earlier';
      buckets[key]!.add(item);
    }
    return [
      if (buckets['today']!.isNotEmpty)
        _NotificationGroup(
          Icons.today_outlined,
          (context) => context.l10n.notificationsToday,
          buckets['today']!,
        ),
      if (buckets['yesterday']!.isNotEmpty)
        _NotificationGroup(
          Icons.history_toggle_off,
          (context) => context.l10n.notificationsYesterday,
          buckets['yesterday']!,
        ),
      if (buckets['earlier']!.isNotEmpty)
        _NotificationGroup(
          Icons.calendar_month_outlined,
          (context) => context.l10n.notificationsEarlier,
          buckets['earlier']!,
        ),
    ];
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: unread
          ? scheme.primaryContainer.withValues(alpha: 0.35)
          : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        side: BorderSide(
          color: unread
              ? scheme.primary.withValues(alpha: 0.4)
              : scheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () => _open(context, unread),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Space.md,
          vertical: Space.xs,
        ),
        leading: Container(
          width: Layout.iconTile,
          height: Layout.iconTile,
          decoration: BoxDecoration(
            color: unread ? scheme.primary : scheme.primaryContainer,
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          child: Icon(
            _iconFor(notification.type),
            size: Layout.navIcon,
            color: unread ? scheme.onPrimary : scheme.onPrimaryContainer,
          ),
        ),
        title: Text(
          notification.title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(notification.body),
            const SizedBox(height: Space.xs),
            Text(
              '${Formatters.dateTime(notification.createdAt)} · '
              '${_typeLabel(context.l10n, notification.type)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        trailing: unread
            ? Icon(Icons.circle, size: Space.sm, color: scheme.primary)
            : null,
      ),
    );
  }

  void _open(BuildContext context, bool unread) {
    if (unread) {
      unawaited(context.read<NotificationsCubit>().markRead(notification.id));
    }
    final route = routeForNotification(notification);
    if (route != null) {
      context.go(route);
    }
  }

  static String _typeLabel(AppLocalizations l10n, String type) =>
      switch (type) {
        'check_in' => l10n.notifTypeCheckIn,
        'check_out' => l10n.notifTypeCheckOut,
        'monthly_pass_expiring' => l10n.notifTypePassExpiring,
        'monthly_pass_renewed' => l10n.notifTypePassRenewed,
        'pass_renewal_paid' => l10n.notifTypePassRenewalPaid,
        'overstay' => l10n.notifTypeOverstay,
        'shift_closed' => l10n.notifTypeShiftClosed,
        'public_reservation' => l10n.notifTypeReservation,
        'waitlist_joined' || 'waitlist_offer' => l10n.notifTypeWaitlist,
        'cash_anomaly' => l10n.notifTypeCashAnomaly,
        'exit_backdated' => l10n.notifTypeExitBackdated,
        'exit_free_validation' => l10n.notifTypeExitFreeValidation,
        'feedback_low' => l10n.notifTypeFeedbackLow,
        'fiscal_document_failed' => l10n.notifTypeFiscalFailed,
        'fiscal_resolution_low' => l10n.notifTypeFiscalResolutionLow,
        'device_offline' ||
        'device_online' ||
        'device_auth_failed' => l10n.devicesTitle,
        'bay_mismatch' || 'bay_sensor_unhealthy' => l10n.baySensorsTitle,
        'online_payment' => l10n.notifTypeOnlinePayment,
        'online_payment_review' => l10n.notifTypeOnlinePaymentReview,
        'lpr_pending' || 'lpr_exit' || 'lpr_blacklisted' => l10n.gateTitle,
        'barrier_manual_open' => l10n.notifTypeBarrierManual,
        'barrier_command_failed' => l10n.notifTypeBarrierFailed,
        'barrier_fault' => l10n.notifTypeBarrierFault,
        _ => l10n.notifTypeGeneric,
      };

  static IconData _iconFor(String type) => switch (type) {
    'check_in' => Icons.login,
    'check_out' => Icons.logout,
    'monthly_pass_expiring' => Icons.card_membership,
    'monthly_pass_renewed' => Icons.autorenew,
    'pass_renewal_paid' => Icons.autorenew,
    'overstay' => Icons.timer_outlined,
    'shift_closed' => Icons.point_of_sale,
    'public_reservation' => Icons.event_available_outlined,
    'waitlist_joined' || 'waitlist_offer' => Icons.hourglass_top_outlined,
    'cash_anomaly' => Icons.report_problem_outlined,
    'exit_backdated' => Icons.history_toggle_off,
    'exit_free_validation' => Icons.money_off_outlined,
    'feedback_low' => Icons.sentiment_dissatisfied_outlined,
    'fiscal_document_failed' ||
    'fiscal_resolution_low' => Icons.receipt_long_outlined,
    'device_offline' ||
    'device_online' ||
    'device_auth_failed' => Icons.router_outlined,
    'bay_mismatch' || 'bay_sensor_unhealthy' => Icons.sensors_outlined,
    'online_payment' => Icons.qr_code_2_outlined,
    'online_payment_review' => Icons.pending_actions_outlined,
    'lpr_pending' || 'lpr_exit' || 'lpr_blacklisted' => Icons.videocam_outlined,
    'barrier_manual_open' ||
    'barrier_command_failed' ||
    'barrier_fault' => Icons.garage_outlined,
    _ => Icons.notifications,
  };
}

/// Text, or an icon when a large text leaves the bar of a phone without room.
class _MarkAllButton extends StatelessWidget {
  const _MarkAllButton({required this.onPressed});

  final VoidCallback? onPressed;

  static const _largeText = 1.3;
  static const _roomyWidth = 600.0;

  @override
  Widget build(BuildContext context) {
    final label = context.l10n.notificationsMarkAll;
    final cramped =
        MediaQuery.textScalerOf(context).scale(1) > _largeText &&
        MediaQuery.sizeOf(context).width < _roomyWidth;
    return cramped
        ? IconButton(
            tooltip: label,
            onPressed: onPressed,
            icon: const Icon(Icons.done_all),
          )
        : TextButton(onPressed: onPressed, child: Text(label));
  }
}
