import 'dart:async';

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/error/failure.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/realtime/local_activity.dart';
import '../../../core/state/submission.dart';
import '../../../core/utils/elapsed.dart';
import '../../../core/utils/vehicle_groups.dart';
import '../../categories/domain/entities/category.dart';
import '../../check_out/domain/entities/slot_board.dart';
import '../../spots/domain/entities/parking_spot.dart';
import '../../spots/presentation/widgets/spot_picker.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/storage/key_value_store.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/capture_guide.dart';
import '../../../core/widgets/photo_strip.dart';
import '../../../core/widgets/plate_input_field.dart';
import '../../../core/widgets/plate_keypad.dart';
import '../../../core/widgets/plate_text.dart';
import '../../evidence/presentation/receipt_evidence_url.dart';
import '../../../core/widgets/receipt_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/status_chip.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/sync_badge.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../../app/di/injection.dart';
import '../../home/application/dashboard_cubit.dart';
import '../../plate_scanning/application/plate_scanning_cubit.dart';
import '../../plate_scanning/domain/repositories/plate_image_capture.dart';
import '../../plate_scanning/presentation/inline_plate_scan.dart';
import '../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../reservations/domain/entities/reservation.dart';
import '../../reservations/domain/repositories/reservation_repository.dart';
import '../../vehicles/domain/repositories/vehicle_repository.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../notifications/presentation/realtime_activity_listener.dart';
import '../application/check_in_cubit.dart';
import '../../loyalty/application/loyalty_status_cubit.dart';
import '../../loyalty/domain/entities/loyalty_status.dart';
import '../../loyalty/presentation/loyalty_progress_chip.dart';
import '../../pricing/application/price_quote_cubit.dart';
import '../../pricing/presentation/price_quote_chip.dart';
import '../application/vehicle_lookup_cubit.dart';
import '../domain/entities/new_vehicle_info.dart';
import '../domain/entities/parking_session.dart';
import '../domain/evidence_policy.dart';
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
    this.reservations,
    this.recordVideo,
    this.vehicles,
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
  final void Function(BuildContext context, String plate)? onMarkExit;

  /// Active holds, so the operator can cancel one when the customer does not
  /// arrive. Optional in tests.
  final ReservationRepository? reservations;

  /// Known plates for the quick suggestions under the field. Optional.
  final VehicleRepository? vehicles;

  /// Test seam: records (or picks) the optional evidence video.
  final Future<XFile?> Function()? recordVideo;

  @override
  State<CheckInPage> createState() => _CheckInPageState();
}

/// A captured photo plus its bytes, decoded once for the thumbnail.
class _Photo {
  const _Photo(this.file, this.bytes);

  final XFile file;
  final Uint8List bytes;
}

class _CheckInPageState extends State<CheckInPage> {
  static const _lookupDebounce = Duration(milliseconds: 500);

  final _plateController = TextEditingController();
  final _plateFocus = FocusNode();
  final _colorController = TextEditingController();
  final _brandController = TextEditingController();
  final List<_Photo> _photos = [];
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
  List<String> _knownPlates = const [];
  bool _knownPlatesLoaded = false;
  bool _knownPlatesLoading = false;
  static const _prefsBox = 'preferences';
  static const _lastPlateKey = 'last_plate';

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
        setState(() => _photos.add(_Photo(image, bytes)));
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
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return;
    }
    final stored = serviceLocator<KeyValueStore>().get(
      _prefsBox,
      _lastPlateKey,
    );
    if (stored is String && stored.isNotEmpty && mounted) {
      setState(() => _lastPlate = stored);
    }
  }

  Future<void> _rememberLastPlate(String plate) async {
    if (!serviceLocator.isRegistered<KeyValueStore>()) {
      return;
    }
    try {
      await serviceLocator<KeyValueStore>().put(
        _prefsBox,
        _lastPlateKey,
        plate,
      );
    } catch (_) {
      // A preference is not worth an error dialog.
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
      builder: (sheetContext) => _HoldsSheet(holds: _activeHolds),
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _plateController.text = selected.plate);
    _plateFocus.requestFocus();
    _lookupNow();
  }

  Future<void> _loadHolds() async {
    final repository = widget.reservations;
    if (repository == null) {
      return;
    }
    try {
      final holds = await repository.listActive();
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

  /// Repeat customers type two letters and pick their plate: no full plate
  /// memory needed from the operator. Loading waits for the first two
  /// characters so opening check-in never downloads the vehicle page.
  Future<void> _loadKnownPlates() async {
    final repository = widget.vehicles;
    if (repository == null) {
      _knownPlatesLoaded = true;
      return;
    }
    if (_knownPlatesLoading) {
      return;
    }
    _knownPlatesLoading = true;
    try {
      final page = await repository.listPage(offset: 0, limit: 200);
      _knownPlatesLoaded = true;
      if (mounted) {
        setState(() {
          _knownPlates = [for (final vehicle in page.items) vehicle.plate];
        });
      }
    } catch (_) {
      // Suggestions are an extra; check-in keeps working without them. Mark
      // the attempt as done so typing does not hammer a failing endpoint.
      _knownPlatesLoaded = true;
    } finally {
      _knownPlatesLoading = false;
    }
  }

  List<String> _plateSuggestions() {
    final typed = _plateController.text
        .replaceAll(RegExp(r'\s'), '')
        .toUpperCase();
    if (typed.length < 2) {
      return const [];
    }
    final matches = <String>[];
    for (final plate in _knownPlates) {
      final normalized = plate.toUpperCase();
      if (normalized != typed && normalized.startsWith(typed)) {
        matches.add(plate);
        if (matches.length == 4) {
          break;
        }
      }
    }
    return matches;
  }

  void _pickPlate(String plate) {
    _plateController.value = TextEditingValue(
      text: plate,
      selection: TextSelection.collapsed(offset: plate.length),
    );
    _onPlateChanged(plate);
    _lookupNow();
  }

  Reservation? _holdFor(String plate) {
    final normalized = plate.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (normalized.isEmpty) {
      return null;
    }
    for (final hold in _activeHolds) {
      if (hold.plate.toUpperCase() == normalized) {
        return hold;
      }
    }
    return null;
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
    final repository = widget.reservations;
    if (!confirmed || !mounted || repository == null) {
      return;
    }
    try {
      await repository.cancel(hold.id);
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
    if (typed.length >= 2 && !_knownPlatesLoaded && !_knownPlatesLoading) {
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
    if (!serviceLocator.isRegistered<LoyaltyStatusCubit>()) {
      return;
    }
    try {
      unawaited(context.read<LoyaltyStatusCubit>().load(plate));
    } on ProviderNotFoundException {
      // No chip in this context.
    }
  }

  LoyaltyStatus? get _loyaltyStatus {
    if (!serviceLocator.isRegistered<LoyaltyStatusCubit>()) {
      return null;
    }
    try {
      final state = context.read<LoyaltyStatusCubit>().state;
      return state is LoyaltyStatusReady ? state.status : null;
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _addPhoto() async {
    if (_photoLimitReached) {
      return;
    }
    final image = await widget.capture.capture();
    if (image == null) {
      return;
    }
    final bytes = await image.readAsBytes();
    if (mounted && !_photoLimitReached) {
      setState(() => _photos.add(_Photo(image, bytes)));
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

  /// Blocked while the plate is already inside: that car must be charged
  /// first (the server would reject a second open session anyway).
  bool _canSubmit(CheckInState state, VehicleLookupState lookup) {
    if (state.submission.isInProgress || lookup is VehicleLookupLoading) {
      return false;
    }
    if (_openSessionIn(state.sessions, _plateController.text) != null) {
      return false;
    }
    return lookup is! VehicleLookupNotFound || _categoryId != null;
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
        HapticFeedback.mediumImpact();
        _resetForm();
        _plateFocus.requestFocus();
        setState(() => _lastPlate = result.plate);
        unawaited(_rememberLastPlate(result.plate));
        unawaited(_loadHolds());
        unawaited(_loadKnownPlates());
        unawaited(context.read<DashboardCubit>().load());
        final message = result.spotCode == null
            ? context.l10n.checkInSuccess(result.plate)
            : context.l10n.checkInSuccessSpot(result.plate, result.spotCode!);
        SemanticsService.announce(message, Directionality.of(context));
        showInfoSnack(context, message);
        unawaited(_showReceipt(context, result));
      case SubmissionFailed(:final message, :final failure):
        showErrorSnack(context, context.l10n.errorText(message, failure));
      default:
        break;
    }
  }

  /// The ticket the customer keeps: it carries the exit QR and can be printed
  /// right away.
  Future<void> _showReceipt(BuildContext context, ParkingSession result) async {
    final evidenceUrl = result.status == ParkingSessionStatus.pendingSync
        ? null
        : await receiptEvidenceUrl(result.id);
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
      onPrint: () => showReceiptPrintSheet(context, data),
    );
    if (mounted) {
      _plateFocus.requestFocus();
    }
  }

  void _refreshFromActivity() {
    unawaited(context.read<CheckInCubit>().loadOpenSessions());
    unawaited(_loadHolds());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RealtimeActivityListener(
      onActivity: _refreshFromActivity,
      child: _scaffold(context, l10n),
    );
  }

  Widget _scaffold(BuildContext context, AppLocalizations l10n) {
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.checkInTitle),
        actions: const [NotificationBell(), EmergencyAction(), SyncBadge()],
      ),
      bottomNavigationBar: _buildSubmitBar(context),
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
                padding: const EdgeInsets.all(16),
                sliver: SliverToBoxAdapter(child: _buildForm(context)),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: _SessionsHeader(
                    open: _sessionsOpen,
                    onToggle: () =>
                        setState(() => _sessionsOpen = !_sessionsOpen),
                  ),
                ),
              ),
              if (_sessionsOpen)
                _OpenSessionsSliver(onMarkExit: widget.onMarkExit),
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
      return _openSessionIn(
        context.watch<CheckInCubit>().state.sessions,
        plate,
      );
    } on ProviderNotFoundException {
      // Isolated tests may not provide the sessions cubit.
      return null;
    }
  }

  /// Capacity group of the vehicle being checked in (cars, motorcycles or the
  /// unlimited heavy group), used to offer that group's bays.
  String? _spotGroup(VehicleLookupState lookup) {
    final String? name = switch (lookup) {
      VehicleLookupFound(:final categoryName) => categoryName,
      VehicleLookupNotFound(:final categories) => switch (_categoryId) {
        final int id => switch (categories) {
          final list =>
            list
                .where((category) => category.id == id)
                .map((category) => category.name)
                .firstOrNull,
        },
        _ => null,
      },
      _ => null,
    };
    if (name == null) {
      return null;
    }
    if (isCarGroup(name)) {
      return 'car';
    }
    if (isMotoGroup(name)) {
      return 'moto';
    }
    return 'heavy';
  }

  /// Bays of the vehicle's group on the configured map. [configured] is false
  /// on sites without a map (or before the group is known), so the picker
  /// stays hidden.
  ({List<ParkingSpot> spots, List<SlotSession> sessions, bool configured})
  _groupMap(VehicleLookupState lookup) {
    final group = _spotGroup(lookup);
    if (group == null) {
      return (spots: const [], sessions: const [], configured: false);
    }
    try {
      final state = context.watch<DashboardCubit>().state;
      if (state is! DashboardLoaded) {
        return (spots: const [], sessions: const [], configured: false);
      }
      final board = state.slotBoard;
      final groupSpots = [
        for (final spot in board.spots)
          if (spot.group.name == group) spot,
      ];
      if (groupSpots.isEmpty) {
        return (spots: const [], sessions: const [], configured: false);
      }
      final ids = {for (final spot in groupSpots) spot.id};
      return (
        spots: groupSpots,
        sessions: [
          for (final session in board.sessions)
            if (session.spotId case final id? when ids.contains(id)) session,
        ],
        configured: true,
      );
    } on ProviderNotFoundException {
      return (spots: const [], sessions: const [], configured: false);
    }
  }

  Widget _buildSpotPicker(BuildContext context, VehicleLookupState lookup) {
    final map = _groupMap(lookup);
    if (!map.configured) {
      return const SizedBox.shrink();
    }
    final occupied = {for (final session in map.sessions) ?session.spotId};
    final free = [
      for (final spot in map.spots)
        if (spot.active && !occupied.contains(spot.id)) spot,
    ];
    final selected = _spotId;
    if (selected != null && !free.any((spot) => spot.id == selected)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _spotId = null);
        }
      });
    }
    return SpotPicker(
      spots: map.spots,
      sessions: map.sessions,
      selectedId: _spotId,
      onSelected: (id) => setState(() => _spotId = id),
    );
  }

  Widget _buildVideoEvidence(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final video = _video;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.videoEvidenceTitle, style: theme.textTheme.titleSmall),
        const SizedBox(height: Space.xs),
        Text(
          l10n.videoEvidenceHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Space.sm),
        if (video == null)
          OutlinedButton.icon(
            key: const Key('check_in_record_video'),
            onPressed: _pickVideo,
            icon: const Icon(Icons.videocam_outlined),
            label: Text(kIsWeb ? l10n.videoPick : l10n.videoRecord),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.video_file_outlined),
              title: Text(
                video.name.isEmpty ? l10n.videoRecorded : video.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(l10n.videoRecordedHint),
              trailing: IconButton(
                key: const Key('check_in_remove_video'),
                tooltip: l10n.videoRemove,
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => _video = null),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFormFields(BuildContext context, VehicleLookupState lookup) {
    final l10n = context.l10n;
    final openSession = _openSessionFor(_plateController.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          icon: Icons.directions_car_outlined,
          title: l10n.checkInVehicleSection,
          subtitle: l10n.checkInVehicleHint,
        ),
        const SizedBox(height: Space.sm),
        _SessionPulse(holds: _activeHolds.length),
        const SizedBox(height: Space.sm),
        if (widget.canScan) ...[
          Tooltip(
            message: l10n.plateScanTooltip,
            child: FilledButton.tonalIcon(
              key: const Key('check_in_scan_plate'),
              onPressed: _scanPlate,
              icon: const Icon(Icons.camera_alt),
              label: Text(l10n.plateScanAction),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_activeHolds.isNotEmpty) ...[
          OutlinedButton.icon(
            key: const Key('check_in_hold_lookup'),
            onPressed: _pickHoldByCode,
            icon: const Icon(Icons.confirmation_number_outlined),
            label: Text(l10n.checkInHoldLookup(_activeHolds.length)),
          ),
          const SizedBox(height: 8),
        ],
        PlateInputField(
          controller: _plateController,
          focusNode: _plateFocus,
          onChanged: _onPlateChanged,
          onSubmitted: (_) => _lookupNow(),
          onKeypad: () => showPlateKeypad(
            context,
            controller: _plateController,
            maxLength: PlateInputField.maxLength,
            onChanged: _onPlateChanged,
          ),
        ),
        if (serviceLocator.isRegistered<LoyaltyStatusCubit>())
          const LoyaltyProgressChip(),
        if (_plateSuggestions() case final suggestions
            when suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final plate in suggestions)
                  ActionChip(
                    avatar: const Icon(Icons.history, size: 18),
                    label: Text(plate),
                    onPressed: () => _pickPlate(plate),
                  ),
              ],
            ),
          ),
        if (openSession != null) _buildAlreadyInside(context, openSession),
        if (_lastPlate != null && _plateController.text.trim().isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: ActionChip(
              avatar: const Icon(Icons.replay, size: 18),
              label: Text(l10n.checkInRepeat(_lastPlate!)),
              onPressed: _repeatLastPlate,
            ),
          ),
        if (_holdFor(_plateController.text) case final hold?) ...[
          const SizedBox(height: 8),
          _HoldBanner(hold: hold, onCancel: () => unawaited(_cancelHold(hold))),
        ],
        const SizedBox(height: 8),
        VehicleLookupSection(state: lookup, registration: _buildRegistration),
        _buildSpotPicker(context, lookup),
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
        SectionHeader(
          icon: Icons.photo_camera_outlined,
          title: l10n.checkInEvidenceSection,
          subtitle: l10n.checkInEvidenceHint,
        ),
        const SizedBox(height: Space.sm),
        AngleGuideBanner(captured: _photos.length),
        const SizedBox(height: Space.xs),
        AngleSlotChips(captured: _photos.length),
        const SizedBox(height: Space.xs),
        PhotoStrip(
          photos: [for (final photo in _photos) photo.bytes],
          max: EvidencePolicy.maxPhotos,
          onAdd: _addPhoto,
          onRemove: _removePhoto,
        ),
        const SizedBox(height: Space.md),
        _buildVideoEvidence(context),
      ],
    );
  }

  /// The car is already parked: say so (announced as it appears) and offer
  /// to charge it right here instead of a duplicate entry.
  Widget _buildAlreadyInside(BuildContext context, ParkingSession session) {
    final theme = Theme.of(context);
    final error = theme.colorScheme.error;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: Space.sm),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: error),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                context.l10n.checkInAlreadyInside(session.plate),
                style: theme.textTheme.bodySmall?.copyWith(color: error),
              ),
            ),
            TextButton(
              key: const Key('check_in_charge_inside'),
              onPressed: () =>
                  (widget.onMarkExit ?? _markExit)(context, session.plate),
              child: Text(context.l10n.checkOutCharge),
            ),
          ],
        ),
      ),
    );
  }

  /// Sticky action bar: the submit stays reachable however long the form is.
  Widget _buildSubmitBar(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: BlocBuilder<VehicleLookupCubit, VehicleLookupState>(
          builder: (context, lookup) => BlocBuilder<CheckInCubit, CheckInState>(
            buildWhen: (previous, current) =>
                previous.submission.isInProgress !=
                    current.submission.isInProgress ||
                previous.sessions != current.sessions,
            builder: (context, state) => _buildSubmit(context, state, lookup),
          ),
        ),
      ),
    );
  }

  Widget _buildSubmit(
    BuildContext context,
    CheckInState state,
    VehicleLookupState lookup,
  ) {
    final submitting = state.submission.isInProgress;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Layout.minTouch),
      child: FilledButton.icon(
        onPressed: _canSubmit(state, lookup)
            ? () => _submit(context, lookup)
            : null,
        icon: submitting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.login),
        label: Text(context.l10n.checkInSubmit),
      ),
    );
  }

  /// Category ids that already reached their capacity (reservations
  /// included). Empty when the dashboard snapshot is unavailable.
  Set<int> _fullCategories(BuildContext context) {
    try {
      final state = context.watch<DashboardCubit>().state;
      if (state is! DashboardLoaded) {
        return const {};
      }
      final full = <int>{
        for (final category in state.categories)
          if (category.isFull) category.categoryId,
      };
      // With group spaces configured, a category is only blocked when its
      // whole group (cars + pickups, or motorcycles) is full.
      if (state.capacity.carsFull) {
        full.addAll([
          for (final category in state.categories)
            if (isCarGroup(category.name)) category.categoryId,
        ]);
      }
      if (state.capacity.motosFull) {
        full.addAll([
          for (final category in state.categories)
            if (isMotoGroup(category.name)) category.categoryId,
        ]);
      }
      return full;
    } on ProviderNotFoundException {
      return const {};
    }
  }

  /// Remaining spaces for the category's group, when the site configured it.
  /// `null` means "no limit / unknown" and the option stays plain.
  String? _availability(String categoryName) {
    try {
      final state = context.watch<DashboardCubit>().state;
      if (state is! DashboardLoaded) {
        return null;
      }
      final capacity = state.capacity;
      final int? remaining;
      if (isCarGroup(categoryName) && capacity.carCapacity > 0) {
        remaining = capacity.carFree;
      } else if (isMotoGroup(categoryName) && capacity.motoCapacity > 0) {
        remaining = capacity.motoFree;
      } else {
        remaining = null;
      }
      if (remaining == null) {
        return null;
      }
      return remaining <= 0
          ? context.l10n.categoryNoSpots
          : context.l10n.categorySpotsLeft(remaining);
    } on ProviderNotFoundException {
      return null;
    }
  }

  /// Up to this many categories are shown as one-tap chips; more fall back
  /// to the dropdown so the form does not grow a wall of chips.
  static const _maxCategoryChips = 5;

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

  String _categoryLabel(Category category, Set<int> full) {
    final l10n = context.l10n;
    if (full.contains(category.id)) {
      return '${category.name} · ${l10n.errorCategoryFull}';
    }
    return [category.name, ?_availability(category.name)].join(' · ');
  }

  Widget _buildCategoryChips(
    BuildContext context,
    VehicleLookupNotFound lookup,
    Set<int> full,
  ) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const PriceQuoteChip(),
        Text(l10n.fieldCategory, style: theme.textTheme.labelLarge),
        const SizedBox(height: Space.xs),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final category in lookup.categories)
              if (category.id case final id?)
                ChoiceChip(
                  key: ValueKey('check_in_category_$id'),
                  selected: _categoryId == id,
                  showCheckmark: false,
                  label: Text(_categoryLabel(category, full)),
                  // A full category cannot take another car.
                  onSelected: full.contains(id)
                      ? null
                      : (_) => _selectCategory(id),
                ),
          ],
        ),
        const SizedBox(height: Space.xs),
        Text(
          full.isEmpty ? l10n.categoryRequiredHelper : l10n.categoryFullHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildRegistration(VehicleLookupNotFound lookup) {
    final l10n = context.l10n;
    final full = _fullCategories(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.newVehicle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 8),
        if (lookup.categories.isEmpty)
          Text(
            l10n.categoriesEmpty,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        else if (lookup.categories.length <= _maxCategoryChips)
          _buildCategoryChips(context, lookup, full)
        else
          DropdownButtonFormField<int>(
            isExpanded: true,
            key: ObjectKey(lookup),
            initialValue: _categoryId,
            decoration: InputDecoration(
              labelText: l10n.fieldCategory,
              helperText: full.isEmpty
                  ? l10n.categoryRequiredHelper
                  : l10n.categoryFullHint,
            ),
            items: [
              for (final category in lookup.categories)
                if (category.id != null)
                  DropdownMenuItem(
                    value: category.id,
                    enabled: !full.contains(category.id),
                    child: Text(_categoryLabel(category, full)),
                  ),
            ],
            onChanged: _selectCategory,
          ),
        const SizedBox(height: 16),
        TextField(
          controller: _colorController,
          decoration: InputDecoration(labelText: l10n.colorOptional),
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _brandController,
          decoration: InputDecoration(labelText: l10n.brandOptional),
          textCapitalization: TextCapitalization.words,
        ),
      ],
    );
  }
}

/// Live context above the form: how many vehicles are inside and how many
/// reservations are waiting, without leaving the check-in flow.

/// Active holds in a sheet: the code the customer shows (#7), the plate, the
/// category and the expiry. Tapping one fills the plate.
class _HoldsSheet extends StatelessWidget {
  const _HoldsSheet({required this.holds});

  final List<Reservation> holds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.md,
                0,
                Space.md,
                Space.sm,
              ),
              child: Text(
                l10n.checkInHoldLookupTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (holds.isEmpty)
              Padding(
                padding: const EdgeInsets.all(Space.md),
                child: Text(l10n.checkInHoldLookupEmpty),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: holds.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final hold = holds[index];
                    final until = Formatters.dateTime(
                      hold.reservedUntil.toLocal(),
                    );
                    return ListTile(
                      key: ValueKey('hold_${hold.id}'),
                      leading: CircleAvatar(
                        child: Text(
                          '#${hold.id}',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                      title: PlateText(hold.plate),
                      subtitle: Text(
                        [
                          if (hold.customerName?.trim().isNotEmpty ?? false)
                            hold.customerName!.trim(),
                          hold.categoryName,
                          '${l10n.bookingUntil} $until',
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.of(context).pop(hold),
                    );
                  },
                ),
              ),
            const SizedBox(height: Space.sm),
          ],
        ),
      ),
    );
  }
}

class _SessionPulse extends StatelessWidget {
  const _SessionPulse({required this.holds});

  final int holds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<CheckInCubit, CheckInState>(
      buildWhen: (previous, current) =>
          previous.sessions.length != current.sessions.length,
      builder: (context, state) => Wrap(
        spacing: Space.sm,
        runSpacing: Space.xs,
        children: [
          StatusChip(
            label: l10n.parkedCount(state.sessions.length),
            tone: state.sessions.isEmpty
                ? StatusTone.neutral
                : StatusTone.success,
            icon: Icons.local_parking_outlined,
          ),
          if (holds > 0)
            StatusChip(
              label: l10n.reservationsCount(holds),
              tone: StatusTone.pending,
              icon: Icons.event_available_outlined,
            ),
        ],
      ),
    );
  }
}

/// Collapsible "vehicles inside" header: shows the count and hides the list
/// when the operator is focused on the form.
class _SessionsHeader extends StatelessWidget {
  const _SessionsHeader({required this.open, required this.onToggle});

  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Radii.sm),
          child: InkWell(
            key: const Key('sessions_toggle'),
            borderRadius: BorderRadius.circular(Radii.sm),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.sm,
                vertical: 14,
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.local_parking_outlined,
                    size: 20,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: BlocBuilder<CheckInCubit, CheckInState>(
                      buildWhen: (previous, current) =>
                          previous.sessions.length != current.sessions.length,
                      builder: (context, state) => Row(
                        children: [
                          Flexible(
                            child: Text(
                              l10n.openSessionsTitle,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          if (state.sessions.isNotEmpty) ...[
                            const SizedBox(width: Space.sm),
                            Badge(label: Text('${state.sessions.length}')),
                          ],
                        ],
                      ),
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0 : -0.25,
                    duration: Motion.short,
                    child: const Icon(Icons.expand_more, size: 20),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// The open session for [plate] among [sessions] (spaces and case ignored).
ParkingSession? _openSessionIn(List<ParkingSession> sessions, String plate) {
  final normalized = plate.replaceAll(RegExp(r'\s'), '').toUpperCase();
  if (normalized.isEmpty) {
    return null;
  }
  for (final session in sessions) {
    if (session.plate.toUpperCase() == normalized) {
      return session;
    }
  }
  return null;
}

/// Lazily built list of open sessions; rebuilds only when the list (or its
/// load status) changes, never on form submissions.
void _markExit(BuildContext context, String plate) =>
    context.push('/check-out?scan=${Uri.encodeQueryComponent(plate)}');

class _OpenSessionsSliver extends StatelessWidget {
  const _OpenSessionsSliver({this.onMarkExit});

  final void Function(BuildContext context, String plate)? onMarkExit;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CheckInCubit, CheckInState>(
      buildWhen: (previous, current) =>
          previous.status != current.status ||
          previous.sessions != current.sessions,
      builder: (context, state) {
        if (state.status == SessionsStatus.loading && state.sessions.isEmpty) {
          return const SliverToBoxAdapter(
            child: SizedBox(height: 180, child: SkeletonList(itemCount: 3)),
          );
        }
        if (state.sessions.isEmpty) {
          return SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                state.loadError == null
                    ? context.l10n.openSessionsEmpty
                    : context.l10n.errorText(
                        state.loadError!,
                        state.loadFailure,
                      ),
              ),
            ),
          );
        }
        return SliverList.builder(
          itemCount: state.sessions.length,
          itemBuilder: (context, index) => _SessionTile(
            session: state.sessions[index],
            onMarkExit: onMarkExit,
          ),
        );
      },
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.session, this.onMarkExit});

  final ParkingSession session;
  final void Function(BuildContext context, String plate)? onMarkExit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      title: Text(session.plate),
      subtitle: Text(
        '${l10n.sessionEntry(Formatters.dateTime(session.entryTime))}'
        ' · ${elapsedLabel(l10n, session.entryTime)}'
        ' · ${l10n.sessionPhotos(session.photoCount)}'
        '${session.leftKeys ? ' · ${l10n.checkInLeftKeysShort}' : ''}',
      ),
      trailing: session.status == ParkingSessionStatus.pendingSync
          ? Chip(label: Text(l10n.statusPendingSync))
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.receipt_long_outlined),
                  tooltip: l10n.receiptView,
                  onPressed: () => _viewReceipt(context),
                ),
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: l10n.markExit,
                  onPressed: () =>
                      (onMarkExit ?? _markExit)(context, session.plate),
                ),
              ],
            ),
      onTap: () => _viewReceipt(context),
    );
  }

  Future<void> _viewReceipt(BuildContext context) async {
    final evidenceUrl = session.status == ParkingSessionStatus.pendingSync
        ? null
        : await receiptEvidenceUrl(session.id);
    if (!context.mounted) {
      return;
    }
    final data = ReceiptData(
      kind: ReceiptKind.checkIn,
      plate: session.plate,
      entryTime: session.entryTime,
      photoCount: session.photoCount,
      pendingSync: session.status == ParkingSessionStatus.pendingSync,
      evidenceUrl: evidenceUrl,
    );
    await showReceipt(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(context, data),
    );
  }
}

class _HoldBanner extends StatelessWidget {
  const _HoldBanner({required this.hold, required this.onCancel});

  final Reservation hold;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(Radii.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.sm,
          Space.sm,
          Space.xs,
          Space.sm,
        ),
        child: Row(
          children: [
            Icon(
              Icons.event_available,
              size: 20,
              color: scheme.onTertiaryContainer,
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.checkInHoldTitle,
                    style: Theme.of(context).textTheme.labelLarge
                        ?.copyWith(color: scheme.onTertiaryContainer),
                  ),
                  Text(
                    l10n.reservationUntil(
                      Formatters.dateTime(hold.reservedUntil.toLocal()),
                    ),
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: scheme.onTertiaryContainer),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: onCancel,
              child: Text(l10n.reservationCancel),
            ),
          ],
        ),
      ),
    );
  }
}
