import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'sync_badge.dart';
import '../../features/emergency/presentation/emergency_action.dart';

/// Template for admin CRUD lists: title, SyncBadge, an "add" FAB with an
/// accessible tooltip, and pull-to-refresh around [body].
class ListPageScaffold extends StatelessWidget {
  const ListPageScaffold({
    super.key,
    required this.title,
    required this.body,
    required this.onRefresh,
    this.onAdd,
    this.addTooltip,
    this.actions = const [],
    this.bottomBar,
  });

  final String title;
  final Widget body;
  final Future<void> Function() onRefresh;
  final VoidCallback? onAdd;
  final String? addTooltip;
  final List<Widget> actions;

  /// Sticky action bar (e.g. a form save button), kept reachable while the
  /// list scrolls.
  final Widget? bottomBar;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      actions: [...actions, const EmergencyAction(), const SyncBadge()],
    ),
    floatingActionButton: onAdd == null
        ? null
        : FloatingActionButton(
            tooltip: addTooltip,
            onPressed: onAdd,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.lg),
            ),
            child: const Icon(Icons.add),
          ),
    body: RefreshIndicator(onRefresh: onRefresh, child: body),
    bottomNavigationBar: bottomBar,
  );
}
