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
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        return;
      }
      setState(() => _ticks++);
      if (_ticks % 60 == 0) {
        unawaited(_loadPreview());
      }
    });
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
    final l10n = context.l10n;
    final session = widget.session;
    final preview = _preview;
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
            SheetTitle(text: session.plate),
            const SizedBox(height: Space.xs),
            Text(
              l10n.sessionEntry(Formatters.dateTime(session.entryTime)),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: Space.xs,
              runSpacing: Space.xs,
              children: [
                if (widget.spotCode case final code?)
                  StatusChip(
                    label: l10n.spotLabel(code),
                    tone: StatusTone.neutral,
                    icon: Icons.grid_view_rounded,
                  ),
                StatusChip(
                  label: elapsedLabel(l10n, session.entryTime),
                  tone: StatusTone.neutral,
                  icon: Icons.timer_outlined,
                ),
                if (isLongStay(session.entryTime))
                  StatusChip(
                    label: l10n.checkOutLongStay,
                    tone: StatusTone.warning,
                    icon: Icons.warning_amber_rounded,
                  ),
                if (session.hasPass)
                  StatusChip(
                    label: l10n.paymentMonthlyPass,
                    tone: StatusTone.success,
                    icon: Icons.card_membership,
                  ),
                if (session.leftKeys)
                  StatusChip(
                    label: l10n.checkInLeftKeysShort,
                    tone: StatusTone.warning,
                    icon: Icons.key_outlined,
                  ),
                if (session.photoCount > 0)
                  StatusChip(
                    label: l10n.sessionPhotos(session.photoCount),
                    tone: StatusTone.neutral,
                    icon: Icons.photo_camera_outlined,
                  ),
                if (session.videoCount > 0)
                  StatusChip(
                    label: l10n.sessionVideos(session.videoCount),
                    tone: StatusTone.neutral,
                    icon: Icons.videocam_outlined,
                  ),
              ],
            ),
            const SizedBox(height: Space.md),
            if (preview != null)
              FareBreakdownView(preview: preview, showTime: false)
            else if (_failed)
              Text(
                l10n.slotEstimateUnavailable,
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              const LinearProgressIndicator(),
            const SizedBox(height: Space.md),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  context.go(
                    '/check-out?scan=${Uri.encodeQueryComponent(session.plate)}',
                  );
                },
                icon: const Icon(Icons.logout),
                label: Text(l10n.navCheckOut),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
