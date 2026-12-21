import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/capture_guide.dart';
import '../../../../core/widgets/photo_strip.dart';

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
  final List<Uint8List> photos;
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
        Text(l10n.damageExitHint, style: theme.textTheme.bodySmall),
        const SizedBox(height: Space.xs),
        AngleGuideBanner(captured: photos.length),
        const SizedBox(height: Space.xs),
        AngleSlotChips(captured: photos.length),
        const SizedBox(height: Space.sm),
        PhotoStrip(
          photos: photos,
          max: maxPhotos,
          title: l10n.damageExitSection,
          addButtonKey: const Key('damage_add_exit_photo'),
          addTooltip: l10n.damageAddPhoto,
          maxReachedLabel: l10n.damagePhotosMaxReached(maxPhotos),
          onAdd: capturing ? null : onAdd,
          onRemove: onRemove,
        ),
      ],
    );
  }
}
