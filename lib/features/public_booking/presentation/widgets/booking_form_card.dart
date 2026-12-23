import '../../../../core/widgets/error_banner.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/icon_tile.dart';
import '../../../../core/widgets/plate_input_field.dart';
import '../../../../core/region/country.dart';
import '../../domain/entities/public_booking.dart';
import '../../domain/phone_rules.dart';
import '../booking_helpers.dart';

/// The reservation form. The vehicle type is picked in the cards above; the
/// card echoes that choice (or its error) right next to the submit so the
/// customer never has to scroll back to find out why nothing happened.
class BookingFormCard extends StatelessWidget {
  const BookingFormCard({
    super.key,
    required this.formKey,
    required this.plate,
    required this.phone,
    required this.name,
    required this.hours,
    required this.submitting,
    required this.error,
    required this.onHours,
    required this.onSubmit,
    required this.onPolicies,
    this.country = Country.co,
    this.categoryName,
    this.categoryError,
    this.captcha,
    this.estimate,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController plate;
  final TextEditingController phone;
  final TextEditingController name;
  final int hours;
  final bool submitting;
  final String? error;
  final ValueChanged<int> onHours;
  final VoidCallback onSubmit;
  final VoidCallback onPolicies;

  /// Lot country: phone hint and rule.
  final Country country;

  /// Name of the category picked above (null until the customer picks one).
  final String? categoryName;

  /// "Elige un tipo de vehículo", shown inside the form after a failed submit.
  final String? categoryError;

  /// Security check shown above the submit (null when not configured).
  final Widget? captcha;

  /// Reference price for the chosen vehicle and duration (null = unknown).
  final BookingEstimate? estimate;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FormTitle(categoryName: categoryName, error: categoryError),
              const SizedBox(height: Space.md),
              _Fields(plate: plate, phone: phone, name: name, country: country),
              const SizedBox(height: Space.xs),
              _DurationPicker(hours: hours, onHours: onHours),
              if (estimate != null) ...[
                const SizedBox(height: Space.sm),
                _EstimateLine(estimate: estimate!),
              ],
              if (captcha != null) ...[
                const SizedBox(height: Space.md),
                captcha!,
              ],
              if (error != null) ...[
                const SizedBox(height: Space.sm),
                ErrorBanner(message: error!),
              ],
              const SizedBox(height: Space.md),
              _SubmitButton(submitting: submitting, onSubmit: onSubmit),
              const SizedBox(height: Space.xs),
              _LegalLine(onPolicies: onPolicies),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormTitle extends StatelessWidget {
  const _FormTitle({required this.categoryName, required this.error});

  final String? categoryName;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chosen = categoryName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const IconTile(icon: Icons.person_outline),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                l10n.bookingFormTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (chosen != null) ...[
          const SizedBox(height: Space.xs),
          Text(
            l10n.publicBookingChosenCategory(categoryLabel(chosen)),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: Space.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Fields extends StatelessWidget {
  const _Fields({
    required this.plate,
    required this.phone,
    required this.name,
    required this.country,
  });

  final TextEditingController plate;
  final TextEditingController phone;
  final TextEditingController name;
  final Country country;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlateInputField(
          controller: plate,
          label: l10n.plateLabel,
          country: country,
          formatHint: true,
          validator: (value) =>
              (value ?? '').trim().length < 3 ? l10n.bookingErrorPlate : null,
        ),
        const SizedBox(height: Space.sm),
        TextFormField(
          controller: phone,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.telephoneNumberNational],
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(13),
          ],
          decoration: InputDecoration(
            labelText: l10n.bookingPhone,
            hintText: bookingPhoneHint(l10n, country),
            helperText: l10n.publicBookingPhoneHelper,
          ),
          validator: (value) =>
              normalizeMobilePhone(value ?? '', country) == null
              ? bookingPhoneError(l10n, country)
              : null,
        ),
        const SizedBox(height: Space.sm),
        TextFormField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.name],
          maxLength: 120,
          decoration: InputDecoration(
            labelText: l10n.bookingName,
            counterText: '',
          ),
          validator: (value) =>
              (value ?? '').trim().isEmpty ? l10n.bookingErrorName : null,
        ),
      ],
    );
  }
}

class _DurationPicker extends StatelessWidget {
  const _DurationPicker({required this.hours, required this.onHours});

  final int hours;
  final ValueChanged<int> onHours;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final until = DateTime.now().add(Duration(hours: hours));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.bookingDuration,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: [
            for (final value in const [1, 2, 4, 8])
              ChoiceChip(
                label: Text(l10n.bookingDurationHours(value)),
                selected: hours == value,
                showCheckmark: false,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                selectedColor: scheme.primaryContainer,
                backgroundColor: scheme.surfaceContainerHigh,
                side: BorderSide(
                  color: hours == value
                      ? scheme.primary.withValues(alpha: 0.55)
                      : scheme.outlineVariant,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                labelStyle: theme.textTheme.labelLarge?.copyWith(
                  color: hours == value
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => onHours(value),
              ),
          ],
        ),
        const SizedBox(height: Space.xs),
        Text(
          l10n.publicBookingHoldUntil(Formatters.time(until)),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// "Estimado por 2 h: $10.000" plus why the final charge can differ.
class _EstimateLine extends StatelessWidget {
  const _EstimateLine({required this.estimate});

  final BookingEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      key: const Key('booking_estimate'),
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(Space.sm),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: scheme.primary.withValues(alpha: 0.16),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const IconTile(icon: Icons.payments_outlined),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.bookingEstimate(
                      estimate.minutes ~/ Duration.minutesPerHour,
                      Money.formatAs(estimate.currency, estimate.amount),
                    ),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: Space.xxs),
                  Text(
                    l10n.bookingEstimateNote,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubmitButton extends StatelessWidget {
  const _SubmitButton({required this.submitting, required this.onSubmit});

  final bool submitting;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FilledButton.icon(
      onPressed: submitting ? null : onSubmit,
      icon: submitting
          ? const SizedBox.square(
              dimension: Space.lg - Space.xs,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.event_available),
      label: Text(submitting ? l10n.bookingSubmitting : l10n.bookingSubmit),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(Layout.primaryAction),
      ),
    );
  }
}

class _LegalLine extends StatelessWidget {
  const _LegalLine({required this.onPolicies});

  final VoidCallback onPolicies;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          l10n.bookingLegal,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        TextButton(
          onPressed: onPolicies,
          style: TextButton.styleFrom(
            minimumSize: const Size(0, Layout.minTouch),
          ),
          child: Text(l10n.bookingPolicies),
        ),
      ],
    );
  }
}
