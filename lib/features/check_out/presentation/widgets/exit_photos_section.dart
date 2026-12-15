import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/capture_guide.dart';

/// Optional exit photos for the damage comparison, or the reason they are
/// unavailable (offline).
class ExitPhotosSection extends StatelessWidget {
  const ExitPhotosSection({
    super.key,
    required this.enabled,
    required this.photos,
    required this.capturing,
    required this.onAdd,
    required this.onRemove,
  });

  static const maxPhotos = 5;

  /// Online and a camera is available.
  final bool enabled;
  final List<XFile> photos;
  final bool capturing;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    if (!enabled) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.xs),
        child: Text(l10n.damageExitOffline, style: theme.textTheme.bodySmall),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Space.sm),
        Text(l10n.damageExitSection, style: theme.textTheme.labelLarge),
        Text(l10n.damageExitHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: Space.xs),
        AngleGuideBanner(captured: photos.length),
        const SizedBox(height: Space.xs),
        AngleSlotChips(captured: photos.length),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            for (var index = 0; index < photos.length; index++)
              Chip(
                label: Text('${index + 1}'),
                onDeleted: () => onRemove(index),
              ),
            if (photos.length < maxPhotos)
              OutlinedButton.icon(
                key: const Key('damage_add_exit_photo'),
                onPressed: capturing ? null : onAdd,
                icon: const Icon(Icons.photo_camera_outlined),
                label: Text(l10n.damageAddPhoto),
              ),
          ],
        ),
      ],
    );
  }
}
