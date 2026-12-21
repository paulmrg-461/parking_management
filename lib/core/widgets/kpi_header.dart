import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'icon_tile.dart';

/// Title row shared by KPI cards: tonal icon, headline, optional subtitle and
/// trailing action (refresh, "see all"...).
class KpiHeader extends StatelessWidget {
  const KpiHeader({
    super.key,
    required this.icon,
    required this.title,
    this.trailing,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconTile(icon: icon),
        const SizedBox(width: Space.sm),
        Expanded(child: _Titles(title: title, subtitle: subtitle)),
        ?trailing,
      ],
    );
  }
}

class _Titles extends StatelessWidget {
  const _Titles({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = this.subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        if (subtitle != null)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
