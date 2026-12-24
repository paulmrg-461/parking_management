import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../check_out/domain/entities/check_out_preview.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../check_out/presentation/widgets/fare_breakdown_view.dart';
import '../../application/dashboard_cubit.dart';
import 'sheet_title.dart';

/// Session details with a one-second clock (elapsed time) and a fare preview
/// refreshed once a minute; the amount is always the server's.
class SessionSheet extends StatefulWidget {
  const SessionSheet({
    super.key,
    required this.session,
    required this.cubit,
    this.spotCode,
  });

  final SlotSession session;
  final DashboardCubit cubit;
  final String? spotCode;

  @override
  State<SessionSheet> createState() => SessionSheetState();
}

class SessionSheetState extends State<SessionSheet> {
  Timer? _ticker;
  int _ticks = 0;
  CheckOutPreview? _preview;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPreview());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!mounted) {
      return;
    }
    setState(() => _ticks++);
    if (_ticks % 60 == 0) {
      unawaited(_loadPreview());
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _loadPreview() async {
    final preview = await widget.cubit.preview(widget.session.sessionId);
    if (!mounted) {
      return;
    }
    setState(() {
      _preview = preview;
      _failed = preview == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Space.md,
          Space.xs,
          Space.md,
          Space.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SessionHeader(
              session: widget.session,
              spotCode: widget.spotCode,
            ),
            const SizedBox(height: Space.md),
            _FareSection(preview: _preview, failed: _failed),
            const SizedBox(height: Space.md),
            _CheckOutButton(plate: widget.session.plate),
          ],
        ),
      ),
    );
  }
}

class _SessionHeader extends StatelessWidget {
  const _SessionHeader({required this.session, this.spotCode});

  final SlotSession session;
  final String? spotCode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SheetTitle(text: session.plate),
        const SizedBox(height: Space.xs),
        Text(
          l10n.sessionEntry(Formatters.dateTime(session.entryTime)),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: Space.sm),
        _SessionChips(session: session, spotCode: spotCode),
      ],
    );
  }
}

class _SessionChips extends StatelessWidget {
  const _SessionChips({required this.session, this.spotCode});

  final SlotSession session;
  final String? spotCode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: Space.xs,
      runSpacing: Space.xs,
      children: [
        if (spotCode case final code?) _spot(l10n, code),
        _elapsed(l10n),
        if (isLongStay(session.entryTime)) _chip(
          l10n.checkOutLongStay,
          StatusTone.warning,
          Icons.warning_amber_rounded,
        ),
        if (session.hasPass) _chip(
          l10n.paymentMonthlyPass,
          StatusTone.success,
          Icons.card_membership,
        ),
        if (session.leftKeys) _chip(
          l10n.checkInLeftKeysShort,
          StatusTone.warning,
          Icons.key_outlined,
        ),
        if (session.photoCount > 0) _chip(
          l10n.sessionPhotos(session.photoCount),
          StatusTone.neutral,
          Icons.photo_camera_outlined,
        ),
        if (session.videoCount > 0) _chip(
          l10n.sessionVideos(session.videoCount),
          StatusTone.neutral,
          Icons.videocam_outlined,
        ),
      ],
    );
  }

  Widget _spot(AppLocalizations l10n, String code) => _chip(
    l10n.spotLabel(code),
    StatusTone.neutral,
    Icons.grid_view_rounded,
  );

  Widget _elapsed(AppLocalizations l10n) => _chip(
    elapsedLabel(l10n, session.entryTime),
    StatusTone.neutral,
    Icons.timer_outlined,
  );

  Widget _chip(String label, StatusTone tone, IconData icon) =>
      StatusChip(label: label, tone: tone, icon: icon);
}

class _FareSection extends StatelessWidget {
  const _FareSection({required this.preview, required this.failed});

  final CheckOutPreview? preview;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final preview = this.preview;
    if (preview != null) {
      return FareBreakdownView(preview: preview, showTime: false);
    }
    if (failed) {
      return Text(
        context.l10n.slotEstimateUnavailable,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    return const LinearProgressIndicator();
  }
}

class _CheckOutButton extends StatelessWidget {
  const _CheckOutButton({required this.plate});

  final String plate;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: () => _openCheckOut(context),
        icon: const Icon(Icons.logout),
        label: Text(context.l10n.navCheckOut),
      ),
    );
  }

  void _openCheckOut(BuildContext context) {
    Navigator.of(context).pop();
    context.go('/check-out?scan=${Uri.encodeQueryComponent(plate)}');
  }
}
