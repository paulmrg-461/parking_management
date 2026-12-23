import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/whatsapp_launcher.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/icon_tile.dart';
import '../../../../core/widgets/metric_card.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../../core/widgets/submission_feedback.dart';
import '../../../online_payments/presentation/widgets/pay_online_panel.dart';
import '../../../settings/domain/whatsapp_url.dart';
import '../../domain/entities/public_evidence.dart';
import 'evidence_photo_grid.dart';
import 'evidence_lot_header.dart';
import '../../domain/entities/session_evidence.dart';

class EvidenceBody extends StatelessWidget {
  const EvidenceBody({
    super.key,
    required this.evidence,
    required this.onOpen,
    this.payReference,
  });

  final PublicEvidence evidence;
  final ValueChanged<String> onOpen;
  final String? payReference;

  Future<void> _call(BuildContext context, String phone) async {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      return;
    }
    try {
      await launchUrl(Uri.parse('tel:$digits'));
    } catch (_) {
      if (context.mounted) {
        showErrorSnack(context, context.l10n.errorUnknown);
      }
    }
  }

  Future<void> _whatsapp(BuildContext context, String raw) => openWhatsapp(
    context,
    whatsappUrl(
      raw,
      text: context.l10n.evidenceWhatsAppMessage(evidence.plate),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(Space.md),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (evidence.lot case final lot?)
                  if (lot.name.isNotEmpty) ...[
                    EvidenceLotHeader(lot: lot),
                    const SizedBox(height: Space.md),
                  ],
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.sm,
                        vertical: Space.xxs,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(Radii.sm),
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.14,
                          ),
                        ),
                      ),
                      child: PlateText(evidence.plate),
                    ),
                    const Spacer(),
                    StatusChip(
                      label: evidence.exitTime == null
                          ? l10n.statusOpen
                          : l10n.statusClosed,
                      tone: evidence.exitTime == null
                          ? StatusTone.warning
                          : StatusTone.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: Space.xs),
                Text(
                  l10n.evidenceKey(evidence.plate),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Space.xs),
                Text(
                  evidence.exitTime == null
                      ? l10n.evidenceEntry(
                          Formatters.dateTime(evidence.entryTime),
                        )
                      : '${l10n.evidenceEntry(Formatters.dateTime(evidence.entryTime))} — '
                            '${Formatters.dateTime(evidence.exitTime!)}',
                  style: theme.textTheme.bodySmall,
                ),
                if (evidence.lot case final lot? when lot.hasContact) ...[
                  const SizedBox(height: Space.md),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      if (lot.phone.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () => _call(context, lot.phone),
                          icon: const Icon(Icons.phone_outlined),
                          label: Text(l10n.evidenceCall),
                        ),
                      if (lot.whatsapp.isNotEmpty)
                        FilledButton.tonalIcon(
                          key: const Key('evidence_whatsapp'),
                          onPressed: () => _whatsapp(context, lot.whatsapp),
                          icon: const Icon(Icons.chat_outlined),
                          label: Text(l10n.evidenceWhatsApp),
                        ),
                    ],
                  ),
                ],
                if (evidence.lot case final lot? when lot.id > 0) ...[
                  const SizedBox(height: Space.md),
                  FilledButton.icon(
                    key: const Key('evidence_book'),
                    onPressed: () => context.push('/reserve?lot=${lot.id}'),
                    icon: const Icon(Icons.event_available),
                    label: Text(l10n.bookingTitle),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (evidence.summary case final summary?) ...[
          const SizedBox(height: Space.md),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: MetricCard(
                    icon: Icons.timer_outlined,
                    label: l10n.evidenceDuration,
                    value: Formatters.duration(l10n, summary.duration),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: MetricCard(
                    icon: summary.hasPass
                        ? Icons.card_membership
                        : Icons.payments_outlined,
                    label: summary.hasPass
                        ? l10n.evidencePassCovered
                        : summary.isOpen
                        ? l10n.evidenceEstimatedAmount
                        : l10n.evidenceChargedAmount,
                    value: Money.formatAs(summary.currency, summary.amount),
                    caption: summary.isOpen && !summary.hasPass
                        ? l10n.evidencePriceMayChange
                        : null,
                    tone: summary.hasPass
                        ? MetricTone.success
                        : MetricTone.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (evidence.summary case final summary?
            when summary.adjustments.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in summary.adjustments)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.fareAdjustmentMerchant(line.label),
                          ),
                        ),
                        Text(
                          '-${Money.formatAs(summary.currency, line.amount)}',
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
        if (evidence.summary case final summary?
            when summary.isOpen && summary.onlinePaymentsEnabled)
          PayOnlinePanel(
            summary: summary,
            plate: evidence.plate,
            payReference: payReference,
          ),
        const SizedBox(height: Space.md),
        if (evidence.isEmpty)
          EmptyState(
            message: l10n.evidenceEmpty,
            icon: Icons.photo_library_outlined,
          )
        else ...[
          Text(
            l10n.evidencePhotos(evidence.photos.length),
            style: theme.textTheme.titleSmall,
          ),
          const SizedBox(height: Space.sm),
          if (evidence.photos.isEmpty)
            Text(l10n.evidenceNoPhotos, style: theme.textTheme.bodySmall),
          if (evidence.photos.isNotEmpty)
            _PhotoGroups(photos: evidence.photos, onOpen: onOpen),
          if (evidence.videos.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Text(
              l10n.evidenceVideos(evidence.videos.length),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: Space.sm),
            for (final video in evidence.videos)
              Card(
                margin: const EdgeInsets.only(bottom: Space.sm),
                child: ListTile(
                  leading: const IconTile(icon: Icons.play_circle_outline),
                  title: Text(l10n.evidencePlayVideo),
                  subtitle: Text(
                    [
                      Formatters.dateTime(video.takenAt),
                      if (video.duration case final duration?)
                        Formatters.duration(context.l10n, duration),
                    ].join(' · '),
                  ),
                  onTap: () => onOpen(video.url),
                ),
              ),
          ],
        ],
        if (evidence.lotId case final lotId?) ...[
          const SizedBox(height: Space.md),
          OutlinedButton.icon(
            key: const Key('evidence_policies'),
            onPressed: () => context.push('/policies?lot=$lotId'),
            icon: const Icon(Icons.gavel_outlined),
            label: Text(l10n.evidenceOpenPolicies),
          ),
        ],
        const SizedBox(height: Space.lg),
        Text(
          l10n.evidenceHelp,
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}


/// Groups public photos by entry/exit once both phases carry media; a single
/// phase keeps the original flat grid.
class _PhotoGroups extends StatelessWidget {
  const _PhotoGroups({required this.photos, required this.onOpen});

  final List<EvidenceMedia> photos;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final entries = [
      for (final photo in photos)
        if (photo.phase == EvidencePhase.entry) photo,
    ];
    final exits = [
      for (final photo in photos)
        if (photo.phase == EvidencePhase.exit) photo,
    ];
    if (entries.isEmpty || exits.isEmpty) {
      return EvidencePhotoGrid(photos: photos, onOpenOriginal: onOpen);
    }
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.publicEvidenceEntry, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: Space.sm),
        EvidencePhotoGrid(
          photos: entries,
          onOpenOriginal: onOpen,
          firstIndex: 1,
          total: photos.length,
        ),
        const SizedBox(height: Space.md),
        Text(l10n.publicEvidenceExit, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: Space.sm),
        EvidencePhotoGrid(
          photos: exits,
          onOpenOriginal: onOpen,
          firstIndex: entries.length + 1,
          total: photos.length,
        ),
      ],
    );
  }
}
