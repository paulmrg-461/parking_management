import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/icon_tile.dart';
import '../../application/branding_cubit.dart';

/// Current logo preview with the upload action.
class SettingsLogoCard extends StatelessWidget {
  const SettingsLogoCard({super.key, required this.name, required this.onPick});

  /// Parking name shown next to the logo (falls back to the app title).
  final String name;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return BlocBuilder<BrandingCubit, BrandingState>(
      builder: (context, branding) {
        final bytes = branding.logoOrNull;
        return Card(
          margin: const EdgeInsets.only(bottom: Space.lg),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: Layout.logoPreview,
                      height: Layout.logoPreview,
                      padding: const EdgeInsets.all(Space.sm),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            scheme.primaryContainer,
                            Color.lerp(
                              scheme.primaryContainer,
                              scheme.secondaryContainer,
                              0.6,
                            )!,
                          ],
                        ),
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.14),
                        ),
                      ),
                      child: bytes == null
                          ? Icon(
                              Icons.local_parking_rounded,
                              size: 36,
                              color: scheme.onPrimaryContainer,
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(Radii.sm),
                              child: Image.memory(
                                bytes,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => Icon(
                                  Icons.broken_image_outlined,
                                  color: scheme.onPrimaryContainer,
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name.isEmpty ? l10n.appTitle : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: Space.xxs),
                          Text(
                            l10n.settingsLogoSection,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonalIcon(
                    onPressed: onPick,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(l10n.settingsLogoPick),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Wide cover shown on the public page.
class SettingsCoverCard extends StatelessWidget {
  const SettingsCoverCard({
    super.key,
    required this.configured,
    required this.onPick,
  });

  final bool configured;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: Space.lg),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(icon: Icons.panorama_outlined),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    l10n.settingsCoverSection,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              configured
                  ? l10n.settingsCoverConfigured
                  : l10n.settingsCoverHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.sm),
            FilledButton.tonalIcon(
              key: const Key('settings_cover_pick'),
              onPressed: onPick,
              icon: const Icon(Icons.image_outlined),
              label: Text(l10n.settingsCoverPick),
            ),
          ],
        ),
      ),
    );
  }
}
