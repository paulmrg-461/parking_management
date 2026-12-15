import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/l10n/region_labels.dart';
import '../../../../core/money/currency.dart';
import '../../../../core/region/country.dart';
import '../../../../core/theme/tokens.dart';
import '../../domain/entities/region_status.dart';

/// Country and currency pickers. Both need the server's [region] (online):
/// the currency is locked once the lot has amounts in it, and neither may
/// leave Colombia/COP while electronic invoicing is on.
class SettingsRegionFields extends StatelessWidget {
  const SettingsRegionFields({
    super.key,
    required this.country,
    required this.currency,
    required this.region,
    required this.onCountry,
    required this.onCurrency,
  });

  final String country;
  final String currency;

  /// `null` = unknown (offline or not loaded): pickers stay disabled.
  final RegionStatus? region;
  final ValueChanged<Country> onCountry;
  final ValueChanged<Currency> onCurrency;

  bool get _regionEditable => region != null && !region!.fiscalEnabled;

  bool get _currencyEditable => _regionEditable && !region!.currencyLocked;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final note = _note(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Rebuilt per value so a country change can move the currency.
        KeyedSubtree(
          key: ValueKey('country-$country'),
          child: DropdownButtonFormField<Country>(
            key: const Key('settings_country'),
            isExpanded: true,
            initialValue: Country.fromCode(country),
            decoration: InputDecoration(
              labelText: l10n.settingsCountry,
              helperText: l10n.settingsCountryHint,
              helperMaxLines: 3,
            ),
            items: [
              for (final option in Country.values)
                DropdownMenuItem(
                  value: option,
                  child: Text(l10n.countryName(option)),
                ),
            ],
            onChanged: _regionEditable ? _pickCountry : null,
          ),
        ),
        const SizedBox(height: Space.md),
        KeyedSubtree(
          key: ValueKey('currency-$currency'),
          child: DropdownButtonFormField<Currency>(
            key: const Key('settings_currency'),
            isExpanded: true,
            initialValue: Currency.fromCode(currency),
            decoration: InputDecoration(
              labelText: l10n.settingsCurrency,
              helperText: l10n.settingsCurrencyHint,
              helperMaxLines: 3,
            ),
            items: [
              for (final option in Currency.values)
                DropdownMenuItem(
                  value: option,
                  child: Text(l10n.currencyName(option)),
                ),
            ],
            onChanged: _currencyEditable ? _pickCurrency : null,
          ),
        ),
        if (note != null) ...[
          const SizedBox(height: Space.sm),
          _RegionNote(key: const Key('settings_region_note'), text: note),
        ],
      ],
    );
  }

  void _pickCountry(Country? value) {
    if (value != null) {
      onCountry(value);
    }
  }

  void _pickCurrency(Currency? value) {
    if (value != null) {
      onCurrency(value);
    }
  }

  /// Why a picker is disabled, most blocking reason first.
  String? _note(BuildContext context) {
    final l10n = context.l10n;
    final status = region;
    if (status == null) {
      return l10n.settingsRegionOffline;
    }
    if (status.fiscalEnabled) {
      return l10n.settingsRegionFiscalOn;
    }
    if (status.currencyLocked) {
      final reasons = status.lockReasons.map(l10n.lockReason).join(', ');
      return l10n.settingsCurrencyLocked(reasons);
    }
    return null;
  }
}

class _RegionNote extends StatelessWidget {
  const _RegionNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.lock_outline,
          size: 18,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
