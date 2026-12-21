import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/icon_tile.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../domain/entities/public_booking.dart';
import '../../../../core/region/country.dart';
import '../../domain/phone_rules.dart';
import '../booking_helpers.dart';

/// "Ya reservaste": retrieve an active hold with the code printed on the
/// confirmation plus the mobile used to book, and cancel it from here. Without
/// this the cancel action would only exist while the confirmation is open.

class BookingLookupCard extends StatefulWidget {
  const BookingLookupCard({
    super.key,
    required this.loading,
    required this.done,
    required this.result,
    required this.error,
    required this.cancelling,
    required this.onLookup,
    required this.onCancel,
    this.country = Country.co,
  });

  final bool loading;
  final bool done;
  final PublicReservation? result;
  final String? error;
  final bool cancelling;
  final void Function(int code, String phone) onLookup;
  final VoidCallback onCancel;

  /// Lot country: the phone is matched in its national form.
  final Country country;

  @override
  State<BookingLookupCard> createState() => BookingLookupCardState();
}

class BookingLookupCardState extends State<BookingLookupCard> {
  final _code = TextEditingController();
  final _phone = TextEditingController();
  String? _invalid;

  @override
  void dispose() {
    _code.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _submit() {
    final l10n = context.l10n;
    final code = int.tryParse(_code.text.trim());
    final phone = normalizeMobilePhone(_phone.text, widget.country);
    if (code == null || code <= 0 || phone == null) {
      setState(() => _invalid = l10n.bookingLookupInvalid);
      return;
    }
    setState(() => _invalid = null);
    FocusScope.of(context).unfocus();
    widget.onLookup(code, phone);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final result = widget.result;
    final error = widget.error ?? _invalid;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const IconTile(icon: Icons.confirmation_number_outlined),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    l10n.bookingLookupTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(
              l10n.bookingLookupHint,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.sm),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: Layout.thumbnail,
                  child: TextField(
                    key: const Key('booking_lookup_code'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(9),
                    ],
                    decoration: InputDecoration(
                      labelText: l10n.bookingLookupCode,
                    ),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: TextField(
                    key: const Key('booking_lookup_phone'),
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(),
                    autofillHints: const [
                      AutofillHints.telephoneNumberNational,
                    ],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(13),
                    ],
                    decoration: InputDecoration(
                      labelText: l10n.bookingLookupPhone,
                      hintText: bookingPhoneHint(l10n, widget.country),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            FilledButton.tonalIcon(
              onPressed: widget.loading ? null : _submit,
              icon: widget.loading
                  ? const SizedBox(
                      width: Space.md + Space.xs,
                      height: Space.md + Space.xs,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search),
              label: Text(
                widget.loading
                    ? l10n.bookingLookupChecking
                    : l10n.bookingLookupAction,
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(Layout.minTouch),
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: Space.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ),
            ],
            if (result != null) ...[
              const SizedBox(height: Space.sm),
              Container(
                padding: const EdgeInsets.all(Space.sm),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(Radii.sm),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n.bookingLookupFound(result.plate),
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StatusChip(
                          label: categoryLabel(result.categoryName),
                          tone: StatusTone.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      '${l10n.bookingUntil} '
                      '${Formatters.dateTime(result.reservedUntil)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    TextButton.icon(
                      onPressed: widget.cancelling
                          ? null
                          : () async {
                              final confirmed = await confirmCancel(
                                context,
                                result.plate,
                              );
                              if (confirmed) {
                                widget.onCancel();
                              }
                            },
                      icon: const Icon(Icons.event_busy_outlined),
                      label: Text(l10n.bookingCancel),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                        minimumSize: const Size(0, Layout.minTouch),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (widget.done) ...[
              const SizedBox(height: Space.sm),
              Text(
                l10n.bookingLookupNotFound,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
