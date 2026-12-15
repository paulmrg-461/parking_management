import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../../core/widgets/receipt_card.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../evidence/presentation/receipt_evidence_url.dart';
import '../../../evidence/application/evidence_link_resolver.dart';
import '../../../receipt_printing/application/receipt_printing.dart';
import 'evidence_launcher.dart';
import '../../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../domain/entities/open_session.dart';

class SessionTile extends StatelessWidget {
  const SessionTile({
    super.key,
    required this.session,
    required this.plate,
    required this.onCharge,
    required this.canReprint,
    this.busy = false,
    this.onOpenEvidence,
    this.evidenceLinks,
    this.receiptPrinting,
  });

  final OpenSession session;
  final String plate;
  final VoidCallback onCharge;
  final bool canReprint;
  final EvidenceLauncher? onOpenEvidence;
  final EvidenceLinkResolver? evidenceLinks;
  final ReceiptPrinting? receiptPrinting;

  /// Its charge flow is running: the button shows progress and is disabled.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final longStay = isLongStay(session.entryTime);
    return Card(
      margin: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.md, Space.xs),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        isThreeLine: true,
        // The whole row charges: a gloved tap anywhere on it opens the flow.
        onTap: busy ? null : onCharge,
        // Phones keep the full width for the plate, chips and actions.
        leading: MediaQuery.sizeOf(context).width < 600
            ? null
            : CircleAvatar(
                backgroundColor: longStay
                    ? scheme.tertiaryContainer
                    : scheme.primaryContainer,
                child: Icon(
                  longStay
                      ? Icons.timer_outlined
                      : Icons.directions_car_outlined,
                  size: 20,
                  color: longStay
                      ? scheme.onTertiaryContainer
                      : scheme.onPrimaryContainer,
                ),
              ),
        title: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: Space.xxs,
            ),
            decoration: BoxDecoration(
              color: longStay
                  ? scheme.tertiaryContainer
                  : scheme.primaryContainer,
              borderRadius: BorderRadius.circular(Radii.sm),
              border: Border.all(
                color: (longStay ? scheme.tertiary : scheme.primary).withValues(
                  alpha: 0.18,
                ),
              ),
            ),
            child: PlateText(plate),
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.sessionEntry(Formatters.dateTime(session.entryTime))),
            const SizedBox(height: Space.xs),
            // Wrap so the elapsed time and chips never overflow when the
            // trailing actions (Cobrar + reprint) narrow the row on phones.
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: Space.xs),
                    Flexible(
                      child: Text(
                        elapsedLabel(l10n, session.entryTime),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (longStay)
                  StatusChip(
                    label: l10n.checkOutLongStay,
                    tone: StatusTone.warning,
                    icon: Icons.warning_amber_outlined,
                  ),
                if (session.hasPass)
                  StatusChip(
                    label: l10n.paymentMonthlyPass,
                    tone: StatusTone.success,
                    icon: Icons.card_membership,
                  ),
                if (session.onlinePaidAmount > 0)
                  StatusChip(
                    label: l10n.checkOutPaidOnline,
                    tone: StatusTone.success,
                    icon: Icons.qr_code_2_outlined,
                  ),
                if (session.leftKeys)
                  StatusChip(
                    label: l10n.checkInLeftKeysShort,
                    tone: StatusTone.neutral,
                    icon: Icons.key_outlined,
                  ),
                if (session.photoCount > 0)
                  ActionChip(
                    avatar: const Icon(Icons.photo_library_outlined, size: 16),
                    label: Text(l10n.sessionEvidenceShort(session.photoCount)),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final launcher = onOpenEvidence;
                      if (launcher != null) {
                        unawaited(launcher(context, session.id, plate));
                      }
                    },
                  ),
              ],
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canReprint)
              AppIconButton(
                tooltip: l10n.checkOutReprintTicket,
                icon: Icons.receipt_long_outlined,
                onPressed: () => _reprintTicket(context),
              ),
            _buildChargeButton(context),
          ],
        ),
      ),
    );
  }

  Widget _buildChargeButton(BuildContext context) => FilledButton(
    key: ValueKey('check_out_charge_${session.id}'),
    onPressed: busy ? null : onCharge,
    child: busy
        ? const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(context.l10n.checkOutCharge),
  );

  /// Reprints the entry ticket (with its exit QR) for a car still inside.
  Future<void> _reprintTicket(BuildContext context) async {
    final evidenceUrl = await receiptEvidenceUrl(
      session.id,
      resolver: evidenceLinks,
    );
    if (!context.mounted) {
      return;
    }
    final data = ReceiptData(
      kind: ReceiptKind.checkIn,
      plate: plate,
      entryTime: session.entryTime,
      photoCount: session.photoCount,
      evidenceUrl: evidenceUrl,
    );
    return showReceipt(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(
        context,
        data,
        printing: receiptPrinting,
      ),
    );
  }
}
