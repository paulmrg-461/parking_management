import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../domain/entities/public_evidence.dart';

/// Photos of the session, two columns on a phone. A tap opens the picture in
/// an in-page zoomable viewer instead of dropping the customer into a bare
/// browser tab; the original stays one tap away from the viewer.
class EvidencePhotoGrid extends StatelessWidget {
  const EvidencePhotoGrid({
    super.key,
    required this.photos,
    required this.onOpenOriginal,
    this.firstIndex = 1,
    this.total,
  });

  final List<EvidenceMedia> photos;
  final ValueChanged<String> onOpenOriginal;
  final int firstIndex;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final columns = MediaQuery.sizeOf(context).width >= 700 ? 4 : 2;
    return GridView.count(
      crossAxisCount: columns,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: Space.sm,
      crossAxisSpacing: Space.sm,
      children: [
        for (var index = 0; index < photos.length; index++)
          EvidencePhotoTile(
            media: photos[index],
            index: firstIndex + index,
            total: total ?? photos.length,
            onTap: () => showEvidencePhotoViewer(
              context,
              media: photos[index],
              onOpenOriginal: onOpenOriginal,
            ),
          ),
      ],
    );
  }
}

/// One thumbnail: progress while it loads, a broken-image mark if the signed
/// URL fails, and the time it was taken so entry and exit shots can be told
/// apart without a server-side phase.
class EvidencePhotoTile extends StatelessWidget {
  const EvidencePhotoTile({
    super.key,
    required this.media,
    required this.index,
    required this.total,
    required this.onTap,
  });

  final EvidenceMedia media;
  final int index;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final when = Formatters.dateTime(media.takenAt);
    return Semantics(
      button: true,
      image: true,
      onTap: onTap,
      label: l10n.evidencePhotoSemantics(index, total, when),
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radii.sm),
          child: Material(
            color: scheme.surfaceContainerHighest,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _PhotoImage(url: media.url),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _TakenAtBadge(text: l10n.evidencePhotoTaken(when)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoImage extends StatelessWidget {
  const _PhotoImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Image.network(
      url,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : Center(
              child: SizedBox.square(
                dimension: Space.lg,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: progress.expectedTotalBytes == null
                      ? null
                      : progress.cumulativeBytesLoaded /
                            progress.expectedTotalBytes!,
                ),
              ),
            ),
      errorBuilder: (_, _, _) => Center(
        child: Icon(
          Icons.broken_image_outlined,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TakenAtBadge extends StatelessWidget {
  const _TakenAtBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ColoredBox(
      color: scheme.scrim.withValues(alpha: 0.6),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.xs,
          vertical: Space.xs,
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(color: scheme.surface),
        ),
      ),
    );
  }
}

/// Full-screen, pinch-to-zoom view of one photo.
Future<void> showEvidencePhotoViewer(
  BuildContext context, {
  required EvidenceMedia media,
  required ValueChanged<String> onOpenOriginal,
}) => showDialog<void>(
  context: context,
  builder: (_) => EvidencePhotoViewer(
    media: media,
    onOpenOriginal: () => onOpenOriginal(media.url),
  ),
);

class EvidencePhotoViewer extends StatelessWidget {
  const EvidencePhotoViewer({
    super.key,
    required this.media,
    required this.onOpenOriginal,
  });

  final EvidenceMedia media;
  final VoidCallback onOpenOriginal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Dialog.fullscreen(
      backgroundColor: theme.colorScheme.scrim,
      child: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(child: _ViewerImage(url: media.url)),
              ),
            ),
            Positioned(
              top: Space.sm,
              right: Space.sm,
              child: AppIconButton(
                key: const Key('evidence_viewer_close'),
                icon: Icons.close,
                tooltip: l10n.actionClose,
                onPressed: () => Navigator.of(context).pop(),
                variant: AppIconButtonVariant.filledTonal,
              ),
            ),
            Positioned(
              left: Space.md,
              right: Space.md,
              bottom: Space.md,
              child: _ViewerFooter(
                takenAt: Formatters.dateTime(media.takenAt),
                onOpenOriginal: onOpenOriginal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ViewerImage extends StatelessWidget {
  const _ViewerImage({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final onScrim = Theme.of(context).colorScheme.surface;
    return Image.network(
      url,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : CircularProgressIndicator(color: onScrim),
      errorBuilder: (_, _, _) =>
          Icon(Icons.broken_image_outlined, color: onScrim, size: Space.xxl),
    );
  }
}

class _ViewerFooter extends StatelessWidget {
  const _ViewerFooter({required this.takenAt, required this.onOpenOriginal});

  final String takenAt;
  final VoidCallback onOpenOriginal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final onScrim = theme.colorScheme.surface;
    return Row(
      children: [
        Expanded(
          child: Text(
            '${l10n.evidencePhotoTaken(takenAt)} · ${l10n.evidenceViewerHint}',
            style: theme.textTheme.bodySmall?.copyWith(color: onScrim),
          ),
        ),
        TextButton.icon(
          onPressed: onOpenOriginal,
          icon: const Icon(Icons.open_in_new),
          label: Text(l10n.evidenceOpenOriginal),
          style: TextButton.styleFrom(
            foregroundColor: onScrim,
            minimumSize: const Size(0, Layout.minTouch),
          ),
        ),
      ],
    );
  }
}
