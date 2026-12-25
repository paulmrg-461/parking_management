import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/error/failure.dart';
import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/region/country.dart';
import '../../../core/money/currency.dart';
import '../../../core/money/money.dart';
import '../../../core/money/money_input.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/list_page_scaffold.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/utils/policy_template.dart';
import '../../../core/widgets/submission_listener.dart';
import '../application/booking_protection_cubit.dart';
import '../application/branding_cubit.dart';
import '../application/settings_cubit.dart';
import '../../spots/application/load_spot_map_summary.dart';
import '../domain/entities/parking_settings.dart';
import '../domain/entities/region_status.dart';
import 'settings_validators.dart';
import 'widgets/map_maintenance_note.dart';
import 'widgets/settings_booking_protection.dart';
import 'widgets/settings_branding_cards.dart';
import 'widgets/settings_region_fields.dart';
import 'widgets/settings_save_bar.dart';
import 'widgets/settings_section_index.dart';

/// Admin-only form for the singleton parking identity plus logo upload.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.pickLogo, this.pickCover, this.spotMap});

  /// Optional map access: when the site already drew bays, out-of-service is
  /// per bay and the count fields are hidden.
  final LoadSpotMapSummary? spotMap;

  /// Test seam: returns the picked logo bytes (or null when cancelled).
  final Future<Uint8List?> Function()? pickLogo;

  /// Test seam for the wide cover shown on the public page.
  final Future<Uint8List?> Function()? pickCover;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _address;
  late final TextEditingController _schedule;
  late final TextEditingController _phone;
  late final TextEditingController _website;
  late final TextEditingController _whatsapp;
  late final TextEditingController _policePhone;
  late final TextEditingController _evidenceRetention;
  late final TextEditingController _grace;
  late final TextEditingController _carCapacity;
  late final TextEditingController _motoCapacity;
  late final TextEditingController _keyCapacity;
  late final TextEditingController _carOutOfService;
  late final TextEditingController _motoOutOfService;
  late final TextEditingController _legalPolicy;
  late final TextEditingController _minVersion;
  late final TextEditingController _onlineGrace;
  late final TextEditingController _onlineMin;
  late final TextEditingController _passCadence;
  String _currency = 'COP';
  String _country = 'CO';
  String _timezone = '';
  bool _onlineEnabled = false;
  bool _passRenewalEnabled = false;
  bool _passRenewalLinks = false;
  final _identityKey = GlobalKey();
  final _emergencyKey = GlobalKey();
  final _spacesKey = GlobalKey();
  final _evidenceKey = GlobalKey();
  final _messagingKey = GlobalKey();
  final _onlineKey = GlobalKey();
  final _bookingKey = GlobalKey();
  final _passRenewalKey = GlobalKey();
  final _preferencesKey = GlobalKey();
  final _legalKey = GlobalKey();

  /// The record in the form. A save compares with it, never with a newer one
  /// loaded meanwhile: that would write the old values over somebody's change.
  ParkingSettings? _base;

  /// The fields as the last save sent them; null when an image is uploaded.
  List<String>? _submitted;
  bool _whatsappAuto = false;
  List<String>? _baseline;
  final _dirtyNotifier = ValueNotifier<bool>(false);
  int _carBays = 0;
  int _carBaysOut = 0;
  int _motoBays = 0;
  int _motoBaysOut = 0;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _address = TextEditingController();
    _schedule = TextEditingController();
    _phone = TextEditingController();
    _website = TextEditingController();
    _whatsapp = TextEditingController();
    _policePhone = TextEditingController();
    _evidenceRetention = TextEditingController();
    _grace = TextEditingController();
    _carCapacity = TextEditingController();
    _motoCapacity = TextEditingController();
    _keyCapacity = TextEditingController();
    _carOutOfService = TextEditingController();
    _motoOutOfService = TextEditingController();
    _legalPolicy = TextEditingController();
    _minVersion = TextEditingController();
    _onlineGrace = TextEditingController();
    _onlineMin = TextEditingController();
    _passCadence = TextEditingController();
    for (final controller in [
      _name,
      _address,
      _schedule,
      _phone,
      _website,
      _whatsapp,
      _policePhone,
      _evidenceRetention,
      _grace,
      _carCapacity,
      _motoCapacity,
      _keyCapacity,
      _carOutOfService,
      _motoOutOfService,
      _legalPolicy,
      _minVersion,
      _onlineGrace,
      _onlineMin,
      _passCadence,
    ]) {
      controller.addListener(_recomputeDirty);
    }
    unawaited(context.read<SettingsCubit>().load());
    unawaited(_loadSpotCounts());
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _schedule.dispose();
    _phone.dispose();
    _website.dispose();
    _whatsapp.dispose();
    _policePhone.dispose();
    _evidenceRetention.dispose();
    _grace.dispose();
    _carCapacity.dispose();
    _motoCapacity.dispose();
    _keyCapacity.dispose();
    _carOutOfService.dispose();
    _motoOutOfService.dispose();
    _legalPolicy.dispose();
    _minVersion.dispose();
    _onlineGrace.dispose();
    _onlineMin.dispose();
    _passCadence.dispose();
    _dirtyNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SettingsCubit>();
    return SubmissionListener<SettingsCubit, SettingsState>(
      submissionOf: (state) =>
          state is SettingsLoaded ? state.submission : null,
      onSuccess: _onSaved,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            unawaited(_confirmLeave(context));
          }
        },
        child: ListPageScaffold(
          title: context.l10n.settingsTitle,
          onRefresh: cubit.load,
          bottomBar: _saveBar(context),
          body: BlocConsumer<SettingsCubit, SettingsState>(
            listenWhen: (previous, current) =>
                current is SettingsLoaded && previous is! SettingsLoaded,
            listener: (context, state) =>
                _seed((state as SettingsLoaded).settings),
            builder: (context, state) => switch (state) {
              SettingsInitial() || SettingsLoading() => const SkeletonList(),
              SettingsFailure(:final message, :final failure) => ErrorState(
                message: context.l10n.errorText(message, failure),
                onRetry: cubit.load,
              ),
              SettingsLoaded() => _form(context, state),
            },
          ),
        ),
      ),
    );
  }

  List<SettingsSection> _sections(BuildContext context) {
    final l10n = context.l10n;
    return [
      (Icons.badge_outlined, l10n.settingsSectionIdentity, _identityKey),
      (
        Icons.local_police_outlined,
        l10n.settingsSectionEmergency,
        _emergencyKey,
      ),
      (Icons.grid_view_rounded, l10n.settingsSectionSpaces, _spacesKey),
      (Icons.photo_camera_outlined, l10n.settingsSectionEvidence, _evidenceKey),
      (Icons.chat_outlined, l10n.settingsSectionMessaging, _messagingKey),
      (Icons.qr_code_2_outlined, l10n.settingsOnlinePayments, _onlineKey),
      if (SettingsBookingProtection.isAvailable(context))
        (bookingProtectionIcon, l10n.settingsBookingProtection, _bookingKey),
      (Icons.autorenew, l10n.settingsPassRenewal, _passRenewalKey),
      (Icons.tune, l10n.settingsSectionPreferences, _preferencesKey),
      (Icons.gavel_outlined, l10n.settingsSectionLegal, _legalKey),
    ];
  }

  /// Bay counts per group, so the form can explain that out-of-service is per
  /// bay once a map exists. Best effort: without a map the counters stay.
  Future<void> _loadSpotCounts() async {
    final loader = widget.spotMap;
    if (loader == null) {
      return;
    }
    final summary = await loader();
    if (!mounted) {
      return;
    }
    setState(() {
      _carBays = summary.carBays;
      _carBaysOut = summary.carOutOfService;
      _motoBays = summary.motoBays;
      _motoBaysOut = summary.motoOutOfService;
    });
  }

  /// Every editable field, so "unsaved changes" needs no per-field listener.
  List<String> _snapshot() => [
    _name.text,
    _address.text,
    _schedule.text,
    _phone.text,
    _website.text,
    _whatsapp.text,
    _policePhone.text,
    _evidenceRetention.text,
    _grace.text,
    _carCapacity.text,
    _motoCapacity.text,
    _keyCapacity.text,
    _carOutOfService.text,
    _motoOutOfService.text,
    _legalPolicy.text,
    _currency,
    _country,
    _timezone,
    _minVersion.text,
    '$_whatsappAuto',
    _onlineGrace.text,
    _onlineMin.text,
    '$_onlineEnabled',
    _passCadence.text,
    '$_passRenewalEnabled',
    '$_passRenewalLinks',
  ];

  bool get _dirty => _baseline != null && !listEquals(_snapshot(), _baseline!);

  void _recomputeDirty() {
    if (!mounted) {
      return;
    }
    final dirty = _dirty;
    if (_dirtyNotifier.value != dirty) {
      _dirtyNotifier.value = dirty;
    }
  }

  /// Settings are a form; leaving by accident should not drop the edits.
  Future<void> _confirmLeave(BuildContext context) async {
    final booking = context.read<BookingProtectionCubit?>();
    if (!_dirty && !(booking?.hasUnsavedEdits ?? false)) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: context.l10n.settingsDiscardTitle,
        body: context.l10n.settingsDiscardBody,
        confirmLabel: context.l10n.settingsDiscard,
        destructive: true,
      ),
    );
    if (discard && context.mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Fills the form, unless it has edits: those stay, with their own base.
  void _seed(ParkingSettings settings) {
    if (_dirty) {
      return;
    }
    _base = settings;
    _name.text = settings.name;
    _address.text = settings.address;
    _schedule.text = settings.schedule;
    _phone.text = settings.phone;
    _website.text = settings.website;
    _whatsapp.text = settings.whatsapp;
    _policePhone.text = settings.policePhone;
    _evidenceRetention.text = settings.evidenceRetentionDays.toString();
    _grace.text = settings.reservationGraceMinutes.toString();
    _carCapacity.text = settings.carCapacity.toString();
    _motoCapacity.text = settings.motoCapacity.toString();
    _keyCapacity.text = settings.keyCapacity.toString();
    _carOutOfService.text = settings.carOutOfService.toString();
    _motoOutOfService.text = settings.motoOutOfService.toString();
    _legalPolicy.text = settings.legalPolicy;
    _minVersion.text = settings.minAppVersion;
    _onlineGrace.text = settings.onlinePaymentGraceMinutes.toString();
    _onlineMin.text = settings.onlinePaymentMinAmount.toString();
    _onlineEnabled = settings.onlinePaymentsEnabled;
    _passCadence.text = settings.passRenewalCadence;
    _passRenewalEnabled = settings.passRenewalEnabled;
    _passRenewalLinks = settings.passRenewalPaymentLinks;
    _currency = settings.currency;
    _country = settings.country;
    _timezone = settings.businessTimezone;
    _whatsappAuto = settings.whatsappAuto;
    _baseline = _snapshot();
    _recomputeDirty();
  }

  void _onSaved(BuildContext context, Object? result) {
    final submitted = _submitted;
    if (result is ParkingSettings) {
      submitted == null ? _afterUpload(result) : _afterSave(result, submitted);
    }
    showInfoSnack(context, context.l10n.settingsSaved);
    unawaited(context.read<BrandingCubit>().load());
  }

  /// What was typed while the save was running is still unsaved.
  void _afterSave(ParkingSettings saved, List<String> submitted) {
    _base = saved;
    _baseline = submitted;
    _recomputeDirty();
  }

  /// An image is stored on its own: the edits in the form are still unsaved.
  /// Their base moves on only when the image is all that changed.
  void _afterUpload(ParkingSettings saved) {
    final base = _base;
    if (_dirty && base != null && saved.version - base.version <= 1) {
      _base = saved;
      return;
    }
    setState(() => _seed(saved));
  }

  Widget _form(BuildContext context, SettingsLoaded state) {
    final l10n = context.l10n;
    final settings = state.settings;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          Space.md,
          Space.md,
          Space.md,
          Space.xxl,
        ),
        children: [
          SettingsLogoCard(name: settings.name, onPick: _uploadLogo),
          SettingsCoverCard(
            configured: settings.hasCover,
            onPick: _uploadCover,
          ),
          if (MediaQuery.sizeOf(context).width >= 720) ...[
            SettingsSectionIndex(sections: _sections(context), onJump: _jumpTo),
            const SizedBox(height: Space.md),
          ],
          _sectionCard(
            headerKey: _identityKey,
            icon: Icons.badge_outlined,
            title: l10n.settingsSectionIdentity,
            children: [
              TextFormField(
                key: const Key('settings_name'),
                controller: _name,
                maxLength: 80,
                decoration: InputDecoration(labelText: l10n.settingsName),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? l10n.fieldRequired
                    : null,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_address'),
                controller: _address,
                maxLength: 160,
                decoration: InputDecoration(labelText: l10n.settingsAddress),
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_schedule'),
                controller: _schedule,
                maxLength: 120,
                decoration: InputDecoration(labelText: l10n.settingsSchedule),
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_phone'),
                controller: _phone,
                maxLength: 32,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: l10n.settingsPhone),
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_website'),
                controller: _website,
                maxLength: 200,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(labelText: l10n.settingsWebsite),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  return text.isNotEmpty && !websitePattern.hasMatch(text)
                      ? l10n.settingsWebsiteInvalid
                      : null;
                },
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_whatsapp'),
                controller: _whatsapp,
                maxLength: 32,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: l10n.settingsWhatsapp),
              ),
            ],
          ),
          _sectionCard(
            headerKey: _emergencyKey,
            icon: Icons.local_police_outlined,
            title: l10n.settingsSectionEmergency,
            children: [
              TextFormField(
                key: const Key('settings_police_phone'),
                controller: _policePhone,
                maxLength: 32,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: l10n.settingsPolicePhone,
                  helperText: l10n.settingsPolicePhoneHint,
                  helperMaxLines: 3,
                  prefixIcon: const Icon(Icons.call_outlined),
                ),
                validator: _emergencyPhone,
              ),
            ],
          ),
          _sectionCard(
            headerKey: _spacesKey,
            icon: Icons.grid_view_rounded,
            title: l10n.settingsSectionSpaces,
            children: [
              TextFormField(
                key: const Key('settings_car_capacity'),
                controller: _carCapacity,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.settingsCarCapacity,
                  helperText: l10n.settingsCapacityHint,
                  helperMaxLines: 2,
                ),
                validator: _capacity,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_moto_capacity'),
                controller: _motoCapacity,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.settingsMotoCapacity,
                  helperText: l10n.settingsCapacityHint,
                  helperMaxLines: 2,
                ),
                validator: _capacity,
              ),
              const SizedBox(height: Space.md),
              if (_carBays > 0)
                MapMaintenanceNote(
                  label: l10n.homeCapacityCars,
                  bays: _carBaysOut,
                )
              else
                TextFormField(
                  key: const Key('settings_car_out_of_service'),
                  controller: _carOutOfService,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l10n.settingsCarOutOfService,
                    helperText: l10n.settingsOutOfServiceHint,
                    helperMaxLines: 2,
                  ),
                  validator: (value) => _outOfService(value, _carCapacity.text),
                ),
              if (_carBays > 0) const SizedBox(height: Space.md),
              if (_motoBays > 0)
                MapMaintenanceNote(
                  label: l10n.homeCapacityMotos,
                  bays: _motoBaysOut,
                )
              else
                TextFormField(
                  key: const Key('settings_moto_out_of_service'),
                  controller: _motoOutOfService,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: l10n.settingsMotoOutOfService,
                    helperText: l10n.settingsOutOfServiceHint,
                    helperMaxLines: 2,
                  ),
                  validator: (value) =>
                      _outOfService(value, _motoCapacity.text),
                ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_key_capacity'),
                controller: _keyCapacity,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.settingsKeyCapacity,
                  helperText: l10n.settingsCapacityHint,
                  helperMaxLines: 2,
                ),
                validator: _capacity,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_reservation_grace'),
                controller: _grace,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.settingsReservationGrace,
                  helperText: l10n.settingsReservationGraceHint,
                  helperMaxLines: 2,
                ),
                validator: (value) {
                  final minutes = int.tryParse((value ?? '').trim());
                  return minutes == null || minutes < 0 || minutes > 120
                      ? l10n.invalidAmount
                      : null;
                },
              ),
              const SizedBox(height: Space.md),
              OutlinedButton.icon(
                key: const Key('settings_spots_map'),
                onPressed: () => context.go('/spots'),
                icon: const Icon(Icons.grid_view_rounded),
                label: Text(l10n.spotsTitle),
              ),
            ],
          ),
          _sectionCard(
            headerKey: _evidenceKey,
            icon: Icons.photo_camera_outlined,
            title: l10n.settingsSectionEvidence,
            children: [
              TextFormField(
                key: const Key('settings_evidence_retention'),
                controller: _evidenceRetention,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: l10n.settingsEvidenceRetention,
                  helperText: l10n.settingsEvidenceRetentionHint,
                  helperMaxLines: 2,
                ),
                validator: (value) {
                  final days = int.tryParse((value ?? '').trim());
                  return days == null || days < 0 || days > 3650
                      ? l10n.invalidAmount
                      : null;
                },
              ),
            ],
          ),
          _sectionCard(
            headerKey: _messagingKey,
            icon: Icons.chat_outlined,
            title: l10n.settingsSectionMessaging,
            children: [
              SwitchListTile(
                key: const Key('settings_whatsapp_auto'),
                contentPadding: EdgeInsets.zero,
                value: _whatsappAuto,
                onChanged: (value) {
                  setState(() => _whatsappAuto = value);
                  _recomputeDirty();
                },
                title: Text(l10n.settingsWhatsappAuto),
                subtitle: Text(l10n.settingsWhatsappAutoHint),
              ),
            ],
          ),
          _sectionCard(
            headerKey: _onlineKey,
            icon: Icons.qr_code_2_outlined,
            title: l10n.settingsOnlinePayments,
            children: [
              SwitchListTile(
                key: const Key('settings_online_enabled'),
                contentPadding: EdgeInsets.zero,
                value: _onlineEnabled,
                onChanged: _colombian
                    ? (value) {
                        setState(() => _onlineEnabled = value);
                        _recomputeDirty();
                      }
                    : null,
                title: Text(l10n.settingsOnlinePayments),
                subtitle: Text(
                  _colombian
                      ? l10n.settingsOnlinePaymentsHint
                      : l10n.settingsOnlineCopOnly,
                ),
              ),
              const SizedBox(height: Space.sm),
              _onlineFields(context, l10n),
            ],
          ),
          SettingsBookingProtection(headerKey: _bookingKey),
          _sectionCard(
            headerKey: _passRenewalKey,
            icon: Icons.autorenew,
            title: l10n.settingsPassRenewal,
            children: [
              SwitchListTile(
                key: const Key('settings_pass_renewal_enabled'),
                contentPadding: EdgeInsets.zero,
                value: _passRenewalEnabled,
                onChanged: (value) {
                  setState(() {
                    _passRenewalEnabled = value;
                    if (!value) {
                      _passRenewalLinks = false;
                    }
                  });
                  _recomputeDirty();
                },
                title: Text(l10n.settingsPassRenewal),
                subtitle: Text(l10n.settingsPassRenewalHint),
              ),
              SwitchListTile(
                key: const Key('settings_pass_renewal_links'),
                contentPadding: EdgeInsets.zero,
                value: _passRenewalLinks,
                onChanged: _passRenewalEnabled && _onlineEnabled && _colombian
                    ? (value) {
                        setState(() => _passRenewalLinks = value);
                        _recomputeDirty();
                      }
                    : null,
                title: Text(l10n.settingsPassRenewalLinks),
                subtitle: Text(l10n.settingsPassRenewalLinksHint),
              ),
              const SizedBox(height: Space.sm),
              TextFormField(
                key: const Key('settings_pass_cadence'),
                controller: _passCadence,
                enabled: _passRenewalEnabled,
                keyboardType: TextInputType.text,
                decoration: InputDecoration(
                  labelText: l10n.settingsPassRenewalCadence,
                ),
                validator: _passCadenceValidator,
              ),
            ],
          ),
          _sectionCard(
            headerKey: _preferencesKey,
            icon: Icons.tune,
            title: l10n.settingsSectionPreferences,
            children: [
              SettingsRegionFields(
                country: _country,
                currency: _currency,
                timezone: _timezone,
                region: state.region,
                onCountry: _pickCountry,
                onCurrency: _pickCurrency,
                onTimezone: _pickTimezone,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('settings_min_app_version'),
                controller: _minVersion,
                keyboardType: TextInputType.text,
                decoration: InputDecoration(
                  labelText: l10n.settingsMinVersion,
                  helperText: l10n.settingsMinVersionHint,
                  helperMaxLines: 3,
                ),
                validator: _version,
              ),
            ],
          ),
          _sectionCard(
            headerKey: _legalKey,
            icon: Icons.gavel_outlined,
            title: l10n.settingsSectionLegal,
            children: [
              TextFormField(
                key: const Key('settings_legal_policy'),
                controller: _legalPolicy,
                minLines: 8,
                maxLines: 20,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(
                  labelText: l10n.settingsLegalPolicy,
                  helperText: l10n.settingsLegalPolicyHint,
                  helperMaxLines: 2,
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  OutlinedButton.icon(
                    key: const Key('settings_legal_reset'),
                    onPressed: () => _resetLegalPolicy(context),
                    icon: const Icon(Icons.restore),
                    label: Text(l10n.settingsLegalReset),
                  ),
                  TextButton.icon(
                    key: const Key('settings_legal_preview'),
                    onPressed: () => _previewLegalPolicy(context),
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text(l10n.settingsLegalPreview),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required Key headerKey,
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) => Card(
    margin: const EdgeInsets.only(bottom: Space.sm),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.sm,
        Space.md,
        Space.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(key: headerKey, icon: icon, title: title),
          const SizedBox(height: Space.sm),
          ...children,
        ],
      ),
    ),
  );

  Widget _onlineFields(BuildContext context, AppLocalizations l10n) {
    final grace = TextFormField(
      key: const Key('settings_online_grace'),
      controller: _onlineGrace,
      enabled: _onlineEnabled && _colombian,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(
        labelText: l10n.settingsOnlineGraceMinutes,
        helperText: _onlineEnabled && _colombian
            ? l10n.settingsOnlineGraceHelper
            : l10n.settingsOnlineDisabledHint,
        helperMaxLines: 2,
      ),
      validator: (value) {
        final minutes = int.tryParse((value ?? '').trim());
        return minutes == null || minutes < 5 || minutes > 120
            ? l10n.invalidAmount
            : null;
      },
    );
    final minAmount = TextFormField(
      key: const Key('settings_online_min_amount'),
      controller: _onlineMin,
      enabled: _onlineEnabled && _colombian,
      keyboardType: TextInputType.number,
      inputFormatters: moneyInputFormatters(),
      decoration: InputDecoration(
        labelText: l10n.settingsOnlineMinAmount,
        helperText: _onlineEnabled && _colombian
            ? l10n.settingsOnlineMinHelper
            : l10n.settingsOnlineDisabledHint,
        helperMaxLines: 2,
      ),
      validator: (value) {
        final amount = Money.parse((value ?? '').trim());
        return amount == null || amount < 0 ? l10n.invalidAmount : null;
      },
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 380
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                grace,
                const SizedBox(height: Space.md),
                minAmount,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: grace),
                const SizedBox(width: Space.md),
                Expanded(child: minAmount),
              ],
            ),
    );
  }

  Widget _saveBar(BuildContext context) {
    final state = context.watch<SettingsCubit>().state;
    final saving = state is SettingsLoaded && state.submission.isInProgress;
    return ValueListenableBuilder<bool>(
      valueListenable: _dirtyNotifier,
      builder: (context, dirty, _) => SettingsSaveBar(
        saving: saving,
        dirty: dirty,
        onSave: () => _save(context, _base ?? ParkingSettings.defaults()),
      ),
    );
  }

  Future<void> _resetLegalPolicy(BuildContext context) async {
    final l10n = context.l10n;
    final cubit = context.read<SettingsCubit>();
    try {
      final template = await cubit.resetLegalPolicy();
      if (!context.mounted) {
        return;
      }
      setState(() => _legalPolicy.text = template);
      _recomputeDirty();
      showInfoSnack(context, l10n.settingsLegalResetDone);
    } on Failure catch (failure) {
      if (context.mounted) {
        showErrorSnack(context, l10n.failure(failure));
      }
    }
  }

  Future<void> _previewLegalPolicy(BuildContext context) async {
    final l10n = context.l10n;
    final rendered = renderPolicyTemplate(
      _legalPolicy.text,
      parking: _name.text,
      address: _address.text,
      schedule: _schedule.text,
      phone: _phone.text,
    );
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.settingsLegalPreviewTitle),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: SelectableText(
              rendered.trim().isEmpty ? l10n.settingsLegalEmpty : rendered,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.actionClose),
          ),
        ],
      ),
    );
  }

  void _jumpTo(GlobalKey key) {
    final target = key.currentContext;
    if (target == null) {
      return;
    }
    unawaited(
      Scrollable.ensureVisible(
        target,
        duration: Motion.short,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  Future<void> _uploadCover() async {
    final pick = widget.pickCover ?? _pickFromGallery;
    final bytes = await pick();
    if (bytes == null || !mounted) {
      return;
    }
    _submitted = null;
    await context.read<SettingsCubit>().uploadCover(bytes);
  }

  /// Currency and the minimum app version affect every device and every
  /// record, so changing them asks first.
  Future<bool> _confirmSensitive(
    BuildContext context,
    ParkingSettings current,
  ) async {
    final l10n = context.l10n;
    final version = _minVersion.text.trim();
    final body = _currency != current.currency
        ? l10n.settingsSensitiveCurrency
        : _timezone != current.businessTimezone
        ? l10n.settingsSensitiveTimezone
        : version.isNotEmpty && version != current.minAppVersion
        ? l10n.settingsSensitiveMinVersion(version)
        : null;
    if (body == null) {
      return true;
    }
    return ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.settingsSensitiveTitle,
        body: body,
        confirmLabel: l10n.settingsSensitiveConfirm,
        destructive: true,
      ),
    );
  }

  Future<void> _save(BuildContext context, ParkingSettings current) async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      showErrorSnack(context, context.l10n.settingsFixErrors);
      return;
    }
    if (!await _confirmSensitive(context, current) || !context.mounted) {
      return;
    }
    _submitted = _snapshot();
    await context.read<SettingsCubit>().save(
      base: current,
      current.copyWith(
        name: _name.text.trim(),
        address: _address.text.trim(),
        schedule: _schedule.text.trim(),
        phone: _phone.text.trim(),
        website: _website.text.trim(),
        whatsapp: _whatsapp.text.trim(),
        policePhone: _policePhone.text.trim(),
        evidenceRetentionDays:
            int.tryParse(_evidenceRetention.text.trim()) ?? 0,
        reservationGraceMinutes: int.tryParse(_grace.text.trim()) ?? 15,
        whatsappAuto: _whatsappAuto,
        carCapacity: int.tryParse(_carCapacity.text.trim()) ?? 0,
        motoCapacity: int.tryParse(_motoCapacity.text.trim()) ?? 0,
        keyCapacity: int.tryParse(_keyCapacity.text.trim()) ?? 0,
        carOutOfService: int.tryParse(_carOutOfService.text.trim()) ?? 0,
        motoOutOfService: int.tryParse(_motoOutOfService.text.trim()) ?? 0,
        legalPolicy: _legalPolicy.text.trim(),
        currency: _currency,
        country: _country,
        businessTimezone: _timezone,
        minAppVersion: _minVersion.text.trim(),
        onlinePaymentsEnabled: _onlineEnabled,
        onlinePaymentGraceMinutes: int.tryParse(_onlineGrace.text.trim()) ?? 15,
        onlinePaymentMinAmount: Money.parse(_onlineMin.text.trim()) ?? 1500,
        passRenewalEnabled: _passRenewalEnabled,
        passRenewalPaymentLinks: _passRenewalLinks,
        passRenewalCadence: _passCadence.text.trim(),
      ),
    );
  }

  /// Wompi and DIAN exist only for Colombian lots billing in pesos.
  bool get _colombian => _country == 'CO' && _currency == 'COP';

  /// A new country proposes its currency (unless locked) and its time zone
  /// (unless a specific one was chosen, the server's rule too), and switches
  /// off what only works in Colombia.
  void _pickCountry(Country country) {
    final region = _region;
    final previous = Country.fromCode(_country);
    setState(() {
      if (_timezone == previous.defaultTimezone) {
        _timezone = country.defaultTimezone;
      }
      _country = country.code;
      if (region != null && !region.currencyLocked) {
        _currency = country.defaultCurrency.code;
      }
      _dropColombianOnly();
    });
    _recomputeDirty();
  }

  void _pickCurrency(Currency currency) {
    setState(() {
      _currency = currency.code;
      _dropColombianOnly();
    });
    _recomputeDirty();
  }

  void _pickTimezone(String timezone) {
    setState(() => _timezone = timezone);
    _recomputeDirty();
  }

  void _dropColombianOnly() {
    if (!_colombian) {
      _onlineEnabled = false;
      _passRenewalLinks = false;
    }
  }

  RegionStatus? get _region {
    final state = context.read<SettingsCubit>().state;
    return state is SettingsLoaded ? state.region : null;
  }

  String? _outOfService(String? value, String capacity) =>
      outOfServiceError(value, capacity, context.l10n);

  String? _capacity(String? value) => capacityError(value, context.l10n);

  String? _passCadenceValidator(String? value) =>
      passCadenceError(value, context.l10n);

  String? _emergencyPhone(String? value) =>
      emergencyPhoneError(value, context.l10n);

  String? _version(String? value) => minVersionError(value, context.l10n);

  Future<void> _uploadLogo() async {
    final pick = widget.pickLogo ?? _pickFromGallery;
    final bytes = await pick();
    if (bytes == null || !mounted) {
      return;
    }
    _submitted = null;
    await context.read<SettingsCubit>().uploadLogo(bytes);
    if (!mounted) {
      return;
    }
    // Refreshes the preview only when the upload reached the backend.
    unawaited(context.read<BrandingCubit>().load());
  }

  static Future<Uint8List?> _pickFromGallery() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
    );
    return file == null ? null : await file.readAsBytes();
  }
}
