import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/maps_launcher.dart';
import '../../../../core/utils/whatsapp_launcher.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../settings/domain/whatsapp_url.dart';
import '../../domain/entities/public_booking.dart';
import '../booking_helpers.dart';

class BookingHero extends StatelessWidget {
  const BookingHero({super.key, required this.availability});

  final PublicBookingAvailability availability;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer,
            Color.lerp(
              scheme.primaryContainer,
              scheme.secondaryContainer,
              0.55,
            )!,
          ],
        ),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (availability.coverUrl case final cover?) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.md),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.network(
                  cover,
                  key: const Key('booking_cover'),
                  fit: BoxFit.cover,
                  semanticLabel: availability.lotName,
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : ColoredBox(color: scheme.surfaceContainerHigh),
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: scheme.surfaceContainerHigh,
                    child: Icon(
                      Icons.photo_outlined,
                      size: 40,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: Space.md),
          ],
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.md),
                child: SizedBox(
                  width: Layout.minTouch + Space.md,
                  height: Layout.minTouch + Space.md,
                  child: availability.logoUrl == null
                      ? ColoredBox(
                          color: scheme.surface,
                          child: Icon(
                            Icons.local_parking,
                            size: 34,
                            color: scheme.primary,
                          ),
                        )
                      : Image.network(
                          availability.logoUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => ColoredBox(
                            color: scheme.surface,
                            child: Icon(
                              Icons.local_parking,
                              size: 34,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      availability.lotName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (availability.address.isNotEmpty)
                      Text(
                        availability.address,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    if (availability.schedule.isNotEmpty)
                      Text(
                        availability.schedule,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          StatusChip(
            label: l10n.bookingOnline,
            tone: StatusTone.success,
            icon: Icons.bolt,
          ),
          const SizedBox(height: Space.sm),
          Text(
            l10n.bookingTitle,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(
            l10n.bookingSubtitle,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (availability.phone.isNotEmpty ||
              availability.whatsapp.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                if (availability.phone.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(Icons.call_outlined, size: 18),
                    label: Text(availability.phone),
                    onPressed: () => callPhone(availability.phone),
                  ),
                if (availability.whatsapp.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(Icons.chat_outlined, size: 18),
                    label: Text(l10n.bookingWhatsApp),
                    onPressed: () => openWhatsapp(
                      context,
                      whatsappUrl(
                        availability.whatsapp,
                        text: l10n.bookingWhatsAppMessage(availability.lotName),
                      ),
                    ),
                  ),
                if (availability.address.isNotEmpty)
                  ActionChip(
                    avatar: const Icon(Icons.directions_outlined, size: 18),
                    label: Text(l10n.bookingDirections),
                    onPressed: () => openMaps(context, availability.address),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
