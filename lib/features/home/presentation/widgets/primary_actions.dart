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
              icon: Icons.login,
              label: l10n.navCheckIn,
              hint: l10n.homeEntryHint,
              onPressed: onEntry,
              primary: true,
            ),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: _BigAction(
              icon: Icons.logout,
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
    final scheme = Theme.of(context).colorScheme;
    final background = primary ? scheme.primary : scheme.secondaryContainer;
    final foreground = primary ? scheme.onPrimary : scheme.onSecondaryContainer;
    return Semantics(
      button: true,
      label: '$label. $hint',
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(Radii.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.md),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 26, color: foreground),
                const SizedBox(height: Space.sm),
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
