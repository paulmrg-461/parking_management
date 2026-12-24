import 'package:flutter/material.dart';

import '../theme/status_colors.dart';
import '../theme/tokens.dart';

enum NoticeTone { warning, success }

/// Something the user has to know about work that did succeed: a [title], what
/// to do next in [lines] and an optional [action]. The text is a live region,
/// so a screen reader announces it and every change of it.
///
/// For a rejected form use `ErrorBanner`.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.title,
    this.lines = const [],
    this.tone = NoticeTone.warning,
    this.action,
  });

  final String title;
  final List<String> lines;
  final NoticeTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final accent = _accent(context);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_icon, color: accent, size: Layout.navIcon),
              const SizedBox(width: Space.sm),
              Expanded(child: _text(context)),
            ],
          ),
          if (action != null) ...[const SizedBox(height: Space.sm), action!],
        ],
      ),
    );
  }

  Widget _text(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurface;
    return MergeSemantics(
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleSmall?.apply(color: color)),
            for (final line in lines) ...[
              const SizedBox(height: Space.xs),
              Text(line, style: theme.textTheme.bodySmall?.apply(color: color)),
            ],
          ],
        ),
      ),
    );
  }

  IconData get _icon => switch (tone) {
    NoticeTone.warning => Icons.info_outline,
    NoticeTone.success => Icons.check_circle_outline,
  };

  Color _accent(BuildContext context) {
    final status = StatusColors.of(context);
    return switch (tone) {
      NoticeTone.warning => status.warning,
      NoticeTone.success => status.success,
    };
  }
}
