import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/whatsapp_launcher.dart';
import '../../../settings/domain/whatsapp_url.dart';
import '../../domain/entities/public_booking.dart';
import '../booking_helpers.dart';

/// Every category is full: offering a form nobody can submit would be a dead
/// end, so the page explains the state and keeps the contact actions (and the
/// lookup, where a returning customer can free their own hold).
class BookingNoSpace extends StatelessWidget {
  const BookingNoSpace({super.key, required this.availability});

  final PublicBookingAvailability availability;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: Layout.iconTile,
                height: Layout.iconTile,
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Icon(
                  Icons.event_busy,
                  size: Layout.navIcon,
                  color: scheme.onErrorContainer,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Text(
                  l10n.bookingNoSpaceTitle,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(
            l10n.bookingNoSpaceHint,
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
                  OutlinedButton.icon(
                    onPressed: () => callPhone(availability.phone),
                    icon: const Icon(Icons.call_outlined),
                    label: Text(availability.phone),
                  ),
                if (availability.whatsapp.isNotEmpty)
                  FilledButton.tonalIcon(
                    onPressed: () => openWhatsapp(
                      context,
                      whatsappUrl(
                        availability.whatsapp,
                        text: l10n.bookingWhatsAppMessage(availability.lotName),
                      ),
                    ),
                    icon: const Icon(Icons.chat_outlined),
                    label: Text(l10n.bookingWhatsApp),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
