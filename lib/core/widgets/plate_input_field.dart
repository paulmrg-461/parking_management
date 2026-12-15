import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../l10n/region_labels.dart';
import '../region/country.dart';
import '../region/lot_region.dart';
import '../region/plate_rules.dart';
import '../utils/platform_hints.dart';
import 'app_icon_button.dart';
import 'plate_text.dart';

/// Upper-cases and strips whitespace while typing, mirroring the domain's
/// `normalizePlate` so what the operator sees is what gets sent; BR and US
/// lots also drop hyphens and dots ([PlateRules.normalize]).
class PlateInputFormatter extends TextInputFormatter {
  PlateInputFormatter([this.country = Country.co]);

  final Country country;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = PlateRules.normalize(newValue.text, country);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Licence-plate text field: large monospace text, normalization, required
/// validation, and a camera suffix when [onScan] is given (scanner
/// supported on this platform).
class PlateInputField extends StatelessWidget {
  const PlateInputField({
    super.key,
    required this.controller,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.onScan,
    this.onKeypad,
    this.autofocus = false,
    this.autofocusOnDesktop = false,
    this.label,
    this.validator,
    this.country,
    this.formatHint = false,
  });

  /// Backend `max_length` for plates.
  static const maxLength = 20;

  final TextEditingController controller;
  final FocusNode? focusNode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onScan;

  /// Opens the on-screen keypad for touch devices; hidden when null.
  final VoidCallback? onKeypad;
  final bool autofocus;

  /// Takes focus on keyboard-first platforms (`isDesktopLike`) without
  /// changing touch devices; Enter always calls [onSubmitted].
  final bool autofocusOnDesktop;
  final String? label;
  final String? Function(String?)? validator;

  /// Lot country for normalization and the hint; the active lot's
  /// ([LotRegion]) when null.
  final Country? country;

  /// Shows an advisory (never blocking) helper when the plate does not look
  /// like the country's usual formats.
  final bool formatHint;

  @override
  Widget build(BuildContext context) {
    final lotCountry = country ?? LotRegion.country;
    if (!formatHint) {
      return _field(context, lotCountry, null);
    }
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) =>
          _field(context, lotCountry, _hint(context, lotCountry, value.text)),
    );
  }

  String? _hint(BuildContext context, Country lotCountry, String plate) {
    if (plate.isEmpty || PlateRules.isTypical(plate, lotCountry)) {
      return null;
    }
    final l10n = context.l10n;
    return l10n.plateUnusualForCountry(l10n.countryName(lotCountry));
  }

  Widget _field(BuildContext context, Country lotCountry, String? hint) {
    final l10n = context.l10n;
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus || (autofocusOnDesktop && isDesktopLike),
      style: PlateText.styleFor(context, PlateSize.large),
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.search,
      autocorrect: false,
      enableSuggestions: false,
      inputFormatters: [
        PlateInputFormatter(lotCountry),
        LengthLimitingTextInputFormatter(maxLength),
      ],
      decoration: InputDecoration(
        labelText: label ?? l10n.plateLabel,
        hintText: l10n.plateHint,
        helperText: hint,
        helperMaxLines: 2,
        suffixIcon: onScan == null && onKeypad == null
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onKeypad != null)
                    AppIconButton(
                      icon: Icons.keyboard_outlined,
                      tooltip: l10n.plateKeypadTooltip,
                      onPressed: onKeypad,
                    ),
                  if (onScan != null)
                    AppIconButton(
                      icon: Icons.photo_camera_outlined,
                      tooltip: l10n.plateScanTooltip,
                      onPressed: onScan,
                    ),
                ],
              ),
      ),
      validator:
          validator ??
          (value) => (value ?? '').trim().isEmpty ? l10n.errorEmptyPlate : null,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
    );
  }
}
