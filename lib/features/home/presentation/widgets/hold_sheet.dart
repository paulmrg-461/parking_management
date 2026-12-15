import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../../core/widgets/submission_feedback.dart';
import '../../../check_out/domain/entities/slot_board.dart';
import '../../../reservations/application/spot_holds_cubit.dart';
import '../../application/dashboard_cubit.dart';
import '../../../lots/presentation/lot_role_context.dart';
import 'sheet_title.dart';

/// Hold details. Admins can release the hold when the customer does not
/// arrive; operators only see the promise.
class HoldSheet extends StatefulWidget {
  const HoldSheet({
    super.key,
    required this.hold,
    required this.cubit,
    this.holds,
  });

  final SlotHold hold;
  final DashboardCubit cubit;
  final SpotHoldsCubit? holds;

  @override
  State<HoldSheet> createState() => HoldSheetState();
}

class HoldSheetState extends State<HoldSheet> {
  bool _busy = false;

  Future<void> _cancel() async {
    final l10n = context.l10n;
    final holds = widget.holds;
    if (holds == null) {
      return;
    }
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.reservationCancelTitle,
        body: l10n.reservationCancelBody(widget.hold.plate),
        confirmLabel: l10n.reservationCancel,
        destructive: true,
      ),
    );
    if (!confirmed || !mounted) {
      return;
    }
    setState(() => _busy = true);
    await holds.release(widget.hold);
    if (!mounted) {
      return;
    }
    if (holds.state case SpotHoldsFailed(:final failure)) {
      setState(() => _busy = false);
      showErrorSnack(context, context.l10n.failure(failure));
      return;
    }
    Navigator.of(context).pop();
    showInfoSnack(context, l10n.reservationCancelled);
    unawaited(widget.cubit.load());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final admin = context.readLotAdmin();
    final canCancel = admin && widget.holds != null && !_busy;
    return SafeArea(
      child: Padding(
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
            SheetTitle(text: widget.hold.plate),
            const SizedBox(height: Space.xs),
            Text(
              l10n.reservationUntil(
                Formatters.dateTime(widget.hold.until.toLocal()),
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: Space.md),
            StatusChip(
              label: l10n.slotReserved,
              tone: StatusTone.warning,
              icon: Icons.event_available,
            ),
            if (canCancel) ...[
              const SizedBox(height: Space.md),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _cancel,
                  icon: const Icon(Icons.event_busy),
                  label: Text(l10n.reservationCancel),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
