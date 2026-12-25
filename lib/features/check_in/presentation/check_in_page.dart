import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/error/failure.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/realtime/local_activity.dart';
import '../../../core/state/submission.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/already_stored_dialog.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/plate_input_field.dart';
import '../../../core/widgets/plate_keypad.dart';
import '../../evidence/presentation/receipt_evidence_url.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/sync_badge.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../evidence/application/evidence_link_resolver.dart';
import '../../home/application/dashboard_cubit.dart';
import '../../plate_scanning/application/plate_scanning_cubit.dart';
import '../../plate_scanning/domain/ports/plate_image_capture.dart';
import '../../plate_scanning/presentation/inline_plate_scan.dart';
import '../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../reservations/domain/entities/reservation.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../notifications/presentation/realtime_activity_listener.dart';
import '../application/check_in_cubit.dart';
import '../application/check_in_holds.dart';
import '../application/known_plates.dart';
import '../application/plate_memory_service.dart';
import '../../loyalty/application/loyalty_status_cubit.dart';
import '../../receipt_printing/application/receipt_printing.dart';
import '../../loyalty/domain/entities/loyalty_status.dart';
import '../../pricing/application/price_quote_cubit.dart';
import '../application/vehicle_lookup_cubit.dart';
import '../domain/entities/new_vehicle_info.dart';
import '../domain/entities/parking_session.dart';
import '../domain/evidence_policy.dart';
import 'widgets/already_stored_entry.dart';
import 'widgets/check_in_helpers.dart';
import 'widgets/evidence_section.dart';
import 'widgets/holds_sheet.dart';
import 'widgets/lot_switch_listener.dart';
import 'widgets/open_sessions_section.dart';
import 'widgets/plate_helpers.dart';
import 'widgets/plate_memory.dart';
import 'widgets/registration_form.dart';
import 'widgets/session_pulse.dart';
import 'widgets/spot_section.dart';
import 'widgets/submit_bar.dart';
import 'widgets/vehicle_lookup_section.dart';

/// Captures a check-in: a scanned or manually entered plate plus optional
/// evidence photos (max [EvidencePolicy.maxPhotos]), submitted to open a new
/// parking session. Also shows the currently open sessions. The plate is
/// looked up (debounced) so a registered vehicle is shown read-only and an
/// unknown one can be registered with the check-in.
class CheckInPage extends StatefulWidget {
  const CheckInPage({
    super.key,
    required this.capture,
    this.canScan = true,
    this.initialPlate,
    this.initialSpotId,
    this.onMarkExit,
    this.holds,
    this.knownPlates,
    this.plateMemory,
    this.evidenceLinks,
    this.receiptPrinting,
    this.recordVideo,
  });

  /// Camera port (injected by the router from get_it; fakes in tests).
  final PlateImageCapture capture;

  /// `false` where on-device plate OCR is unavailable (web): the scan
  /// button is hidden and the plate is typed.
  final bool canScan;

  /// Plate to prefill (e.g. from a reservation): the vehicle lookup runs as
  /// soon as the page opens, saving a retype.
  final String? initialPlate;

  /// Bay tapped on the home slot board (`/check-in?spot=<id>`): preselected
  /// once the vehicle's group shows it as free.
  final int? initialSpotId;

  /// Opens check-out for an open session (injectable for widget tests).
  final MarkExitCallback? onMarkExit;

  /// Active holds, so the operator can cancel one when the customer does not
  /// arrive. Optional in tests.
  final CheckInHolds? holds;

  /// Known plates for the quick suggestions under the field. Optional.
  final KnownPlates? knownPlates;

  /// Remembers the last plate checked in on this device. Optional.
  final PlateMemoryService? plateMemory;

  /// Builds the receipt's token evidence link; injected by the router.
  final EvidenceLinkResolver? evidenceLinks;

  /// Printing adapters injected by the router; null disables printing.
  final ReceiptPrinting? receiptPrinting;

  /// Test seam: records (or picks) the optional evidence video.
  final Future<XFile?> Function()? recordVideo;

  @override
  State<CheckInPage> createState() => _CheckInPageState();
}

class _CheckInPageState extends State<CheckInPage> {
  static const _lookupDebounce = Duration(milliseconds: 500);

  final _plateController = TextEditingController();
  final _plateFocus = FocusNode();
  final _colorController = TextEditingController();
  final _brandController = TextEditingController();
  final List<CheckInPhoto> _photos = [];
  Timer? _debounce;
  int? _categoryId;
  int? _quoteCategoryId;
  int? _spotId;

  /// Bay requested by the deep link; re-applied when the category changes
  /// and consumed by a successful check-in.
  int? _requestedSpotId;
  XFile? _video;
  String? _lastPlate;
  bool _sessionsOpen = true;
  bool _leftKeys = false;
  List<Reservation> _activeHolds = const [];
  late final _knownPlates = widget.knownPlates ?? KnownPlates(null);

  bool get _photoLimitReached => _photos.length >= EvidencePolicy.maxPhotos;

  @override
  void initState() {
    super.initState();
    _requestedSpotId = widget.initialSpotId;
    _spotId = _requestedSpotId;
    unawaited(context.read<CheckInCubit>().loadOpenSessions());
    unawaited(_loadHolds());
    // Fresh capacity snapshot so full categories are disabled in the
    // registration dropdown even on a deep link.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _refreshDashboard();
      _restoreLastPlate();
      _prefillPlate();
    });
  }

  @override
  void didUpdateWidget(CheckInPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final spot = widget.initialSpotId;
    if (spot != null && spot != oldWidget.initialSpotId) {
      setState(() => _requestedSpotId = _spotId = spot);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _plateController.dispose();
    _plateFocus.dispose();
    _colorController.dispose();
    _brandController.dispose();
    super.dispose();
  }

  Future<void> _scanPlate() async {
    final cubit = context.read<PlateScanningCubit>();
    final image = await captureAndScan(cubit, widget.capture);
    if (image != null && mounted && !_photoLimitReached) {
      final bytes = await image.readAsBytes();
      if (mounted && !_photoLimitReached) {
        setState(() => _photos.add(CheckInPhoto(image, bytes)));
      }
    }
  }

  void _onPlateDetected(String plate) {
    if (!mounted) {
      return;
    }
    setState(() => _plateController.text = plate);
    _lookupNow();
  }

  void _onPlateUnreadable(String message, String prefill) {
    if (!mounted) {
      return;
    }
    if (prefill.isNotEmpty) {
      setState(() => _plateController.text = prefill);
    }
    _plateFocus.requestFocus();
    showErrorSnack(context, message);
  }

  void _prefillPlate() {
    final plate = widget.initialPlate?.trim();
    if (plate == null || plate.isEmpty) {
      return;
    }
    _plateController.text = plate;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _lookupNow();
      }
    });
  }

  void _restoreLastPlate() {
    final stored = widget.plateMemory?.readLastPlate();
    if (stored != null && mounted) {
      setState(() => _lastPlate = stored);
    }
  }

  void _repeatLastPlate() {
    final plate = _lastPlate;
    if (plate == null) {
      return;
    }
    setState(() => _plateController.text = plate);
    _lookupNow();
    _plateFocus.requestFocus();
  }

  /// The customer shows the code from the web confirmation: list the active
  /// holds so reception can pick one instead of asking for the plate.
  Future<void> _pickHoldByCode() async {
    await _loadHolds();
    if (!mounted) {
      return;
    }
    final selected = await showModalBottomSheet<Reservation>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => HoldsSheet(holds: _activeHolds),
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _plateController.text = selected.plate);
    _plateFocus.requestFocus();
    _lookupNow();
  }

  Future<void> _loadHolds() async {
    final holdsService = widget.holds;
    if (holdsService == null) {
      return;
    }
    try {
      final holds = await holdsService.active();
      if (mounted) {
        setState(() => _activeHolds = holds);
      }
    } catch (_) {
      // The hold banner is an extra; check-in keeps working without it.
    }
  }

  /// The check-in form only needs the capacity snapshot (full categories).
  /// When the shell already loaded the dashboard, refresh that one value
  /// instead of re-fetching the six KPI reads.
  void _refreshDashboard() {
    try {
      final dashboard = context.read<DashboardCubit>();
      if (dashboard.state is DashboardLoaded) {
        unawaited(dashboard.refreshCapacity());
      } else {
        unawaited(dashboard.load());
      }
    } on ProviderNotFoundException {
      // Isolated tests may not provide the dashboard cubit.
    }
  }

  Future<void> _loadKnownPlates() async {
    if (await _knownPlates.load() && mounted) {
      setState(() {});
    }
  }

  void _pickPlate(String plate) {
    _plateController.value = TextEditingValue(
      text: plate,
      selection: TextSelection.collapsed(offset: plate.length),
    );
    _onPlateChanged(plate);
    _lookupNow();
  }

  Future<void> _cancelHold(Reservation hold) async {
    final l10n = context.l10n;
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.reservationCancelTitle,
        body: l10n.reservationCancelBody(hold.plate),
        confirmLabel: l10n.reservationCancel,
        destructive: true,
      ),
    );
    final holdsService = widget.holds;
    if (!confirmed || !mounted || holdsService == null) {
      return;
    }
    try {
      await holdsService.cancel(hold.id);
      await _loadHolds();
      if (mounted) {
        showInfoSnack(context, l10n.reservationCancelled);
      }
    } on Failure catch (failure) {
      if (mounted) {
        showErrorSnack(context, context.l10n.failure(failure));
      }
    }
  }

  void _onPlateChanged(String _) {
    setState(() {});
    final typed = _plateController.text.replaceAll(RegExp(r'\s'), '');
    if (typed.length >= 2 && !_knownPlates.loaded && !_knownPlates.loading) {
      unawaited(_loadKnownPlates());
    }
    _debounce?.cancel();
    _debounce = Timer(_lookupDebounce, _lookupNow);
  }

  void _lookupNow() {
    _debounce?.cancel();
    unawaited(context.read<VehicleLookupCubit>().lookup(_plateController.text));
    _refreshLoyalty(_plateController.text);
  }

  /// The loyalty chip is a read-only convenience; a missing cubit is fine.
  void _refreshLoyalty(String plate) {
    try {
      unawaited(context.read<LoyaltyStatusCubit>().load(plate));
    } on ProviderNotFoundException {
      // No chip in this context.
    }
  }

  LoyaltyStatus? get _loyaltyStatus {
    try {
      final state = context.read<LoyaltyStatusCubit>().state;
      return state is LoyaltyStatusReady ? state.status : null;
    } on ProviderNotFoundException {
      return null;
    }
  }

  bool _hasLoyalty(BuildContext context) {
    try {
      context.read<LoyaltyStatusCubit>();
      return true;
    } on ProviderNotFoundException {
      return false;
    }
  }

  Future<void> _addPhoto() async {
    if (_photoLimitReached) {
      return;
    }
    try {
      final image = await widget.capture.capture();
      if (image == null) {
        return;
      }
      final bytes = await image.readAsBytes();
      if (mounted && !_photoLimitReached) {
        setState(() => _photos.add(CheckInPhoto(image, bytes)));
      }
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, context.l10n.scanQrCameraError);
      }
    }
  }

  void _removePhoto(int index) {
    setState(() => _photos.removeAt(index));
  }

  Future<XFile?> _defaultRecordVideo() {
    final picker = ImagePicker();
    return picker.pickVideo(
      source: ImageSource.camera,
      maxDuration: const Duration(seconds: EvidencePolicy.maxVideoSeconds),
    );
  }

  Future<void> _pickVideo() async {
    try {
      final video = await (widget.recordVideo ?? _defaultRecordVideo)();
      if (video == null || !mounted) {
        return;
      }
      if (await video.length() > EvidencePolicy.maxVideoBytes) {
        if (mounted) {
          showErrorSnack(context, context.l10n.errorVideoTooLarge);
        }
        return;
      }
      if (mounted) {
        setState(() => _video = video);
      }
    } catch (_) {
      if (mounted) {
        showErrorSnack(context, context.l10n.videoPickFailed);
      }
    }
  }

  void _submit(BuildContext context, VehicleLookupState lookup) {
    unawaited(
      context.read<CheckInCubit>().submitCheckIn(
        plate: _plateController.text,
        photos: [for (final photo in _photos) photo.file],
        newVehicle: lookup is VehicleLookupNotFound ? _newVehicleInfo() : null,
        leftKeys: _leftKeys,
        spotId: _spotId,
        video: _video,
      ),
    );
  }

  NewVehicleInfo? _newVehicleInfo() {
    final categoryId = _categoryId;
    if (categoryId == null) {
      return null;
    }
    return NewVehicleInfo(
      categoryId: categoryId,
      color: _optionalText(_colorController),
      brand: _optionalText(_brandController),
    );
  }

  String? _optionalText(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  void _resetForm() {
    _debounce?.cancel();
    _plateController.clear();
    _colorController.clear();
    _brandController.clear();
    setState(() {
      _photos.clear();
      _categoryId = null;
      _spotId = null;
      _requestedSpotId = null;
      _video = null;
      _leftKeys = false;
    });
    context.read<VehicleLookupCubit>().reset();
  }

  void _onSubmission(BuildContext context, CheckInState state) {
    switch (state.submission) {
      case SubmissionSucceeded<ParkingSession>(:final result):
        LocalActivity.remember('check_in', result.id);
        unawaited(HapticFeedback.mediumImpact());
        _resetForm();
        _plateFocus.requestFocus();
        setState(() => _lastPlate = result.plate);
        final memory = widget.plateMemory;
        if (memory != null) {
          unawaited(memory.writeLastPlate(result.plate));
        }
        unawaited(_loadHolds());
        unawaited(_loadKnownPlates());
        unawaited(context.read<DashboardCubit>().load());
        final message = _successMessage(context, result);
        unawaited(
          SemanticsService.announce(message, Directionality.of(context)),
        );
        showInfoSnack(context, message);
        unawaited(_showReceipt(context, result));
      case SubmissionFailed() when state.alreadyStored != null:
        _resetForm();
        unawaited(context.read<DashboardCubit>().load());
        unawaited(_showAlreadyStored(context, state.alreadyStored!));
      case SubmissionFailed(:final message, :final failure):
        showErrorSnack(context, context.l10n.errorText(message, failure));
      default:
        break;
    }
  }

  /// The first attempt did register the car: what was saved, and its ticket.
  Future<void> _showAlreadyStored(
    BuildContext context,
    ParkingSession stored,
  ) async {
    final choice = await AlreadyStoredDialog.show(
      context,
      alreadyStoredEntry(context.l10n, stored),
    );
    if (!context.mounted) {
      return;
    }
    if (choice == AlreadyStoredChoice.open) {
      await _showReceipt(context, stored);
    } else {
      _plateFocus.requestFocus();
    }
  }

  /// Queued entries say so: the operator must not think the server has it.
  String _successMessage(BuildContext context, ParkingSession result) {
    final l10n = context.l10n;
    if (result.status == ParkingSessionStatus.pendingSync) {
      return l10n.checkInQueued(result.plate);
    }
    final spot = result.spotCode;
    return spot == null
        ? l10n.checkInSuccess(result.plate)
        : l10n.checkInSuccessSpot(result.plate, spot);
  }

  /// The ticket the customer keeps: it carries the exit QR and can be printed
  /// right away.
  Future<void> _showReceipt(BuildContext context, ParkingSession result) async {
    final evidenceUrl = result.status == ParkingSessionStatus.pendingSync
        ? null
        : await receiptEvidenceUrl(result.id, resolver: widget.evidenceLinks);
    if (!context.mounted) {
      return;
    }
    final data = ReceiptData(
      kind: ReceiptKind.checkIn,
      plate: result.plate,
      entryTime: result.entryTime,
      photoCount: result.photoCount,
      pendingSync: result.status == ParkingSessionStatus.pendingSync,
      loyaltyVisits: _loyaltyStatus?.visits,
      loyaltyRequired: _loyaltyStatus?.required,
      evidenceUrl: evidenceUrl,
    );
    await showReceipt(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(
        context,
        data,
        printing: widget.receiptPrinting,
      ),
    );
    if (mounted) {
      _plateFocus.requestFocus();
    }
  }

  void _refreshFromActivity() {
    unawaited(context.read<CheckInCubit>().loadOpenSessions());
    unawaited(_loadHolds());
  }

  /// Categories, bays and open sessions belong to a lot: ask again for the
  /// typed plate in the new one.
  void _onLotSwitched() {
    setState(() {
      _categoryId = null;
      _spotId = null;
      _requestedSpotId = null;
    });
    context.read<VehicleLookupCubit>().reset();
    _lookupNow();
    _refreshFromActivity();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LotSwitchListener(
      onSwitched: _onLotSwitched,
      child: RealtimeActivityListener(
        onActivity: _refreshFromActivity,
        child: _scaffold(context, l10n),
      ),
    );
  }

  Widget _scaffold(BuildContext context, AppLocalizations l10n) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.checkInTitle),
        actions: const [NotificationBell(), EmergencyAction(), SyncBadge()],
      ),
      bottomNavigationBar: CheckInSubmitBar(
        plate: _plateController.text,
        categoryId: _categoryId,
        onSubmit: (lookup) => _submit(context, lookup),
      ),
      body: PlateScanListener(
        onDetected: _onPlateDetected,
        onUnreadable: _onPlateUnreadable,
        child: BlocListener<CheckInCubit, CheckInState>(
          listenWhen: (previous, current) =>
              submissionJustFailed(previous.submission, current.submission) ||
              submissionJustSucceeded(previous.submission, current.submission),
          listener: _onSubmission,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(Space.md),
                sliver: SliverToBoxAdapter(child: _buildForm(context)),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
                sliver: SliverToBoxAdapter(
                  child: SessionsHeader(
                    open: _sessionsOpen,
                    onToggle: () =>
                        setState(() => _sessionsOpen = !_sessionsOpen),
                  ),
                ),
              ),
              if (_sessionsOpen)
                OpenSessionsSliver(
                  onMarkExit: widget.onMarkExit,
                  onRegister: _plateFocus.requestFocus,
                  evidenceLinks: widget.evidenceLinks,
                  receiptPrinting: widget.receiptPrinting,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    return BlocConsumer<VehicleLookupCubit, VehicleLookupState>(
      listenWhen: (previous, current) =>
          current is VehicleLookupNotFound || current is VehicleLookupFound,
      listener: (context, lookup) {
        if (lookup is VehicleLookupFound) {
          _refreshQuote(lookup.vehicle.categoryId);
          return;
        }
        setState(() {
          _categoryId = null;
          _spotId = _requestedSpotId;
        });
      },
      builder: (context, lookup) => _buildFormFields(context, lookup),
    );
  }

  /// Open session for the typed plate, if the local list knows it.
  ParkingSession? _openSessionFor(String plate) {
    try {
      return openSessionIn(context.watch<CheckInCubit>().state.sessions, plate);
    } on ProviderNotFoundException {
      // Isolated tests may not provide the sessions cubit.
      return null;
    }
  }

  Widget _buildFormFields(BuildContext context, VehicleLookupState lookup) {
    final l10n = context.l10n;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              icon: Icons.directions_car_outlined,
              title: l10n.checkInVehicleSection,
              subtitle: l10n.checkInVehicleHint,
            ),
            const SizedBox(height: Space.sm),
            SessionPulse(holds: _activeHolds.length),
            const SizedBox(height: Space.sm),
            PlateActions(
              canScan: widget.canScan,
              onScan: _scanPlate,
              holdCount: _activeHolds.length,
              onFindHold: _pickHoldByCode,
            ),
            _buildPlateField(context),
            _buildPlateHints(context),
            const SizedBox(height: Space.sm),
            VehicleLookupSection(
              state: lookup,
              registration: _buildRegistration,
            ),
            SpotSection(
              lookup: lookup,
              categoryId: _categoryId,
              selectedId: _spotId,
              onSelected: (id) => setState(() => _spotId = id),
              onStale: () => setState(() => _spotId = null),
            ),
            SwitchListTile(
              key: const Key('check_in_left_keys'),
              contentPadding: EdgeInsets.zero,
              value: _leftKeys,
              onChanged: (value) => setState(() => _leftKeys = value),
              title: Text(l10n.checkInLeftKeys),
              subtitle: Text(l10n.checkInLeftKeysHint),
              secondary: const Icon(Icons.key_outlined),
            ),
            const SizedBox(height: Space.md),
            EvidenceSection(
              photos: _photos,
              video: _video,
              onAddPhoto: _addPhoto,
              onRemovePhoto: _removePhoto,
              onPickVideo: _pickVideo,
              onRemoveVideo: () => setState(() => _video = null),
            ),
          ],
        ),
      ),
    );
  }

  /// Desktop/web take the cursor on open (type the plate right away); touch
  /// devices do not, so the keyboard never pops up uninvited.
  Widget _buildPlateField(BuildContext context) => PlateInputField(
    controller: _plateController,
    focusNode: _plateFocus,
    autofocusOnDesktop: true,
    onChanged: _onPlateChanged,
    onSubmitted: _onPlateSubmitted,
    formatHint: true,
    onKeypad: () => showPlateKeypad(
      context,
      controller: _plateController,
      maxLength: PlateInputField.maxLength,
      onChanged: _onPlateChanged,
    ),
  );

  /// Enter looks the plate up; Enter again on a resolved, submittable plate
  /// registers the entry (no mouse needed for a repeat customer).
  void _onPlateSubmitted(String _) {
    final lookup = context.read<VehicleLookupCubit>().state;
    final state = context.read<CheckInCubit>().state;
    final typed = _plateController.text.replaceAll(RegExp(r'\s'), '');
    final resolved =
        lookup is VehicleLookupFound &&
        lookup.vehicle.plate.toUpperCase() == typed.toUpperCase();
    final ready = canSubmitCheckIn(
      state: state,
      lookup: lookup,
      plate: typed,
      categoryId: _categoryId,
    );
    if (resolved && ready) {
      _submit(context, lookup);
    } else {
      _lookupNow();
    }
  }

  Widget _buildPlateHints(BuildContext context) {
    final plate = _plateController.text;
    final inside = _openSessionFor(plate);
    return PlateHints(
      showLoyalty: _hasLoyalty(context),
      suggestions: _knownPlates.suggestionsFor(plate),
      onPick: _pickPlate,
      insidePlate: inside?.plate,
      onChargeInside: () =>
          (widget.onMarkExit ?? markExit)(context, inside!.plate),
      repeatPlate: plate.trim().isEmpty ? _lastPlate : null,
      onRepeat: _repeatLastPlate,
      hold: holdForPlate(_activeHolds, plate),
      onCancelHold: () {
        final hold = holdForPlate(_activeHolds, plate);
        if (hold != null) {
          unawaited(_cancelHold(hold));
        }
      },
    );
  }

  Widget _buildRegistration(VehicleLookupNotFound lookup) => RegistrationForm(
    lookup: lookup,
    categoryId: _categoryId,
    onCategory: _selectCategory,
    colorController: _colorController,
    brandController: _brandController,
  );

  void _selectCategory(int? id) {
    setState(() {
      _categoryId = id;
      _spotId = _requestedSpotId;
    });
    _refreshQuote(id);
  }

  /// The check-in price chip is a convenience: a missing cubit (isolated
  /// tests) or a failed quote never blocks the form.
  void _refreshQuote(int? categoryId) {
    if (categoryId == null || categoryId == _quoteCategoryId) {
      return;
    }
    _quoteCategoryId = categoryId;
    try {
      unawaited(context.read<PriceQuoteCubit>().load(categoryId));
    } on ProviderNotFoundException {
      // No chip in this context.
    }
  }
}
