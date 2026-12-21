import '../../../../core/widgets/error_banner.dart';

import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/widgets/copyable_code.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/whatsapp_launcher.dart';
import '../../../settings/domain/whatsapp_url.dart';
import '../../domain/entities/public_booking.dart';
import '../booking_helpers.dart';

/// The customer freed the space: thank them and offer a new booking.
class BookingCancelled extends StatelessWidget {
  const BookingCancelled({super.key, required this.onAnother});

  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            const SizedBox(height: Space.xxl),
            Center(
              child: Container(
                width: Space.xxl + Space.xxl,
                height: Space.xxl + Space.xxl,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.14),
                  ),
                ),
                child: Icon(
                  Icons.event_busy_outlined,
                  size: Space.xl + Space.sm,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              l10n.bookingCancelledTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              l10n.bookingCancelledHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.lg),
            FilledButton.icon(
              onPressed: onAnother,
              icon: const Icon(Icons.add),
              label: Text(l10n.bookingAnother),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(Layout.primaryAction),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BookingConfirmation extends StatelessWidget {
  const BookingConfirmation({
    super.key,
    required this.reservation,
    required this.cancelling,
    required this.error,
    required this.onAnother,
    required this.onCancel,
  });

  final PublicReservation reservation;
  final bool cancelling;
  final String? error;
  final VoidCallback onAnother;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            const SizedBox(height: Space.xl),
            Center(
              child: Container(
                width: Space.xxl + Space.xxl,
                height: Space.xxl + Space.xxl,
                decoration: BoxDecoration(
                  color: status.success.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: status.success.withValues(alpha: 0.35),
                  ),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: Space.xl + Space.sm,
                  color: status.success,
                ),
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              l10n.bookingSuccessTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              l10n.bookingSuccessHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.lg),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CopyableCode(
                      code: '${reservation.id}',
                      text: '#${reservation.id}',
                      label: l10n.bookingCode,
                      copyTooltip: l10n.publicBookingCopyCode,
                      copiedMessage: l10n.publicBookingCodeCopied,
                      valueKey: const Key('booking_code'),
                      buttonKey: const Key('booking_copy_code'),
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      l10n.publicBookingKeepCode,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Divider(height: Space.lg),
                    BookingDetailRow(
                      label: l10n.bookingPlateDetail,
                      value: reservation.plate,
                    ),
                    BookingDetailRow(
                      label: l10n.bookingCategoryDetail,
                      value: categoryLabel(reservation.categoryName),
                    ),
                    BookingDetailRow(
                      label: l10n.bookingUntil,
                      value: Formatters.dateTime(reservation.reservedUntil),
                    ),
                    if (reservation.address.isNotEmpty)
                      BookingDetailRow(
                        label: l10n.bookingAddress,
                        value: reservation.address,
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Space.md),
            if (reservation.phone.isNotEmpty || reservation.whatsapp.isNotEmpty)
              Row(
                children: [
                  if (reservation.phone.isNotEmpty)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => callPhone(reservation.phone),
                        icon: const Icon(Icons.call_outlined),
                        label: Text(l10n.bookingCall),
                      ),
                    ),
                  if (reservation.phone.isNotEmpty &&
                      reservation.whatsapp.isNotEmpty)
                    const SizedBox(width: Space.sm),
                  if (reservation.whatsapp.isNotEmpty)
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () => openWhatsapp(
                          context,
                          whatsappUrl(
                            reservation.whatsapp,
                            text: l10n.bookingWhatsAppMessage(
                              reservation.lotName,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.chat_outlined),
                        label: Text(l10n.bookingWhatsApp),
                      ),
                    ),
                ],
              ),
            const SizedBox(height: Space.md),
            TextButton.icon(
              onPressed: onAnother,
              icon: const Icon(Icons.add),
              label: Text(l10n.bookingAnother),
            ),
            if (error != null) ...[
              const SizedBox(height: Space.sm),
              ErrorBanner(message: error!),
            ],
            const SizedBox(height: Space.sm),
            TextButton.icon(
              onPressed: cancelling ? null : onCancel,
              icon: cancelling
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.event_busy_outlined),
              label: Text(l10n.bookingCancel),
              style: TextButton.styleFrom(
                foregroundColor: scheme.error,
                minimumSize: const Size(0, Layout.minTouch),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BookingDetailRow extends StatelessWidget {
  const BookingDetailRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The code the customer needs to look the hold up later: large, copyable and
/// announced as one unit.
