import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/capture_guide.dart';
import '../../../../core/widgets/photo_strip.dart';
import '../../../../core/widgets/section_header.dart';
import '../../domain/evidence_policy.dart';
import 'check_in_helpers.dart';

/// Evidence section: angle guide, photo strip and the optional video.
class EvidenceSection extends StatelessWidget {
  const EvidenceSection({
    super.key,
    required this.photos,
    required this.video,
    required this.onAddPhoto,
    required this.onRemovePhoto,
    required this.onPickVideo,
    required this.onRemoveVideo,
  });

  final List<CheckInPhoto> photos;
  final XFile? video;
  final VoidCallback onAddPhoto;
  final ValueChanged<int> onRemovePhoto;
  final VoidCallback onPickVideo;
  final VoidCallback onRemoveVideo;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          icon: Icons.photo_camera_outlined,
          title: l10n.checkInEvidenceSection,
          subtitle: l10n.checkInEvidenceHint,
        ),
        const SizedBox(height: Space.sm),
        AngleGuideBanner(captured: photos.length),
        const SizedBox(height: Space.xs),
        AngleSlotChips(captured: photos.length),
        const SizedBox(height: Space.xs),
        PhotoStrip(
          photos: [for (final photo in photos) photo.bytes],
          max: EvidencePolicy.maxPhotos,
          onAdd: onAddPhoto,
          onRemove: onRemovePhoto,
        ),
        const SizedBox(height: Space.md),
        _VideoEvidence(
          video: video,
          onPick: onPickVideo,
          onRemove: onRemoveVideo,
        ),
      ],
    );
  }
}

class _VideoEvidence extends StatelessWidget {
  const _VideoEvidence({
    required this.video,
    required this.onPick,
    required this.onRemove,
  });

  final XFile? video;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.videoEvidenceTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: Space.xs),
        Text(
          l10n.videoEvidenceHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Space.sm),
        if (video case final video?)
          _recorded(context, video)
        else
          OutlinedButton.icon(
            key: const Key('check_in_record_video'),
            onPressed: onPick,
            icon: const Icon(Icons.videocam_outlined),
            label: Text(kIsWeb ? l10n.videoPick : l10n.videoRecord),
          ),
      ],
    );
  }

  Widget _recorded(BuildContext context, XFile video) {
    final l10n = context.l10n;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.video_file_outlined),
        title: Text(
          video.name.isEmpty ? l10n.videoRecorded : video.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(l10n.videoRecordedHint),
        trailing: AppIconButton(
          key: const Key('check_in_remove_video'),
          tooltip: l10n.videoRemove,
          icon: Icons.delete_outline,
          onPressed: onRemove,
        ),
      ),
    );
  }
}
