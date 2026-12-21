import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';

/// Sticky save action. While [saving] the button shows a 20x20 spinner and
/// ignores taps, so a slow connection cannot double-submit the form. A subtle
/// live-region note appears as soon as the form differs from the saved data.
class SettingsSaveBar extends StatelessWidget {
  const SettingsSaveBar({
    super.key,
    required this.saving,
    required this.onSave,
    this.dirty = false,
  });

  final bool saving;
  final VoidCallback onSave;
  final bool dirty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      elevation: 3,
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: Space.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSize(
                duration: Motion.short,
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: dirty
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: Space.sm),
                        child: Semantics(
                          liveRegion: true,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.circle,
                                size: Space.sm,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: Space.xs),
                              Text(
                                context.l10n.settingsUnsavedChanges,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              FilledButton.icon(
                key: const Key('settings_save'),
                onPressed: saving ? null : onSave,
                icon: saving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(context.l10n.actionSave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
