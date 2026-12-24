import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/receipt/payment_method.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/whatsapp_launcher.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../../core/widgets/submission_feedback.dart';
import '../../../feedback/application/feedback_link_resolver.dart';
import '../../../feedback/presentation/receipt_feedback_url.dart';
import '../../../invoicing/domain/entities/fiscal_document.dart';
import '../../../invoicing/domain/entities/fiscal_resolution.dart';
import '../../../invoicing/domain/entities/fiscal_settings.dart';
import '../../../invoicing/presentation/widgets/fiscal_customer_form.dart';
import '../../../settings/application/whatsapp_mode.dart';
import '../../../settings/domain/whatsapp_url.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/receipt_card.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../evidence/application/session_evidence_loader.dart';
import '../../../evidence/presentation/session_evidence_sheet.dart';
import '../../../receipt_printing/application/receipt_printing.dart';
import '../../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../application/history_action_result.dart';
import '../../application/vehicle_history_cubit.dart';
import '../../domain/entities/vehicle_history.dart';
import '../customer_message.dart';

class HistorySessionTile extends StatelessWidget {
  const HistorySessionTile({
    super.key,
    required this.session,
    required this.plate,
    required this.onCharge,
    this.phone,
    this.evidenceLoader,
    this.feedbackLinks,
    this.receiptPrinting,
  });

  final VehicleHistorySession session;
  final String plate;
  final void Function(BuildContext context, String plate) onCharge;
  final String? phone;
  final SessionEvidenceLoader? evidenceLoader;
  final FeedbackLinkResolver? feedbackLinks;
  final ReceiptPrinting? receiptPrinting;

  ReceiptData _receiptFor(FiscalDocSummary? fiscal, String? feedbackUrl) =>
      ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: plate,
        entryTime: session.entryTime,
        exitTime: session.exitTime,
        amountCharged: session.amountCharged,
        ticketNumber: session.ticketNumber,
        paymentMethod: session.paymentMethod,
        discountAmount: session.discountAmount,
        discountReason: session.discountReason,
        grossAmount: session.grossAmount,
        adjustments: session.adjustments,
        feedbackUrl: feedbackUrl,
        fiscalNumber: fiscal?.fullNumber,
        fiscalType: fiscal == null
            ? null
            : (fiscal.docType == FiscalDocType.invoice ? 'invoice' : 'pos'),
        cufe: fiscal?.status.isAccepted ?? false ? fiscal?.cufe : null,
        fiscalQr: fiscal?.status.isAccepted ?? false ? fiscal?.qrData : null,
        fiscalPending: fiscal != null && !fiscal.status.isAccepted,
      );

  Future<void> _sendWhatsapp(BuildContext context) async {
    if (whatsappAutoEnabled(context)) {
      await _queueReceipt(context);
      return;
    }
    final feedbackUrl = await receiptFeedbackUrl(
      session.id,
      plate: plate,
      resolver: feedbackLinks,
    );
    if (!context.mounted) {
      return;
    }
    final url = whatsappUrl(
      phone!,
      text: receiptWhatsappMessage(
        l10n: context.l10n,
        plate: plate,
        session: session,
        feedbackUrl: feedbackUrl,
      ),
    );
    await openWhatsapp(context, url);
  }

  Future<void> _notifyReady(BuildContext context) async {
    if (whatsappAutoEnabled(context)) {
      await _queueReady(context);
      return;
    }
    final url = whatsappUrl(
      phone!,
      text: vehicleReadyWhatsappMessage(l10n: context.l10n, plate: plate),
    );
    await openWhatsapp(context, url);
  }

  void _showQueued(BuildContext context, HistoryActionResult<void> result) {
    switch (result) {
      case HistoryResultOk():
        showInfoSnack(context, context.l10n.whatsappQueued);
      case HistoryResultFailure(:final failure):
        showErrorSnack(context, context.l10n.failure(failure));
      case HistoryResultUnavailable():
        break;
    }
  }

  Future<void> _queueReady(BuildContext context) async {
    final cubit = context.read<VehicleHistoryCubit>();
    final result = await cubit.enqueueReadyWhatsapp(
      phone: phone!,
      plate: plate,
    );
    if (context.mounted) {
      _showQueued(context, result);
    }
  }

  /// Automated path: the dispatcher sends it through the WhatsApp API.
  Future<void> _queueReceipt(BuildContext context) async {
    final cubit = context.read<VehicleHistoryCubit>();
    final result = await cubit.enqueueReceiptWhatsapp(
      phone: phone!,
      plate: plate,
      amountLabel: Formatters.money(session.amountCharged ?? 0),
      ticketNumber: session.ticketNumber,
    );
    if (context.mounted) {
      _showQueued(context, result);
    }
  }

  Future<void> _reprint(BuildContext context) async {
    final cubit = context.read<VehicleHistoryCubit>();
    final fiscal = await cubit.fiscalDocumentFor(session.id);
    if (!context.mounted) {
      return;
    }
    final feedbackUrl = await receiptFeedbackUrl(
      session.id,
      plate: plate,
      resolver: feedbackLinks,
    );
    if (!context.mounted) {
      return;
    }
    final data = _receiptFor(fiscal, feedbackUrl);
    await showReceiptSummary(
      context,
      data,
      onPrint: () =>
          showReceiptPrintSheet(context, data, printing: receiptPrinting),
    );
  }

  Future<void> _issueInvoice(BuildContext context) async {
    final cubit = context.read<VehicleHistoryCubit>();
    final configResult = await cubit.fiscalConfig();
    if (!context.mounted) {
      return;
    }
    final FiscalConfig config;
    switch (configResult) {
      case HistoryResultFailure(:final failure):
        showErrorSnack(context, context.l10n.failure(failure));
        return;
      case HistoryResultUnavailable():
        return;
      case HistoryResultOk(:final value):
        if (!value.enabled) {
          return;
        }
        config = value;
    }
    final choice = await showFiscalCustomerDialog(context, config: config);
    if (choice == null || !context.mounted) {
      return;
    }
    final result = await cubit.issueFiscalDocument(
      session.id,
      customer: choice.customer,
    );
    if (!context.mounted) {
      return;
    }
    switch (result) {
      case HistoryResultOk(:final value)
          when choice.customer != null &&
              value.docType != FiscalDocType.invoice:
        // The sale already had a POS document and the server kept it.
        showErrorSnack(
          context,
          context.l10n.fiscalCustomerIgnoredTitle(value.fullNumber),
        );
      case HistoryResultOk(:final value):
        showInfoSnack(context, context.l10n.invoicingIssued(value.fullNumber));
      case HistoryResultFailure(:final failure):
        showErrorSnack(context, context.l10n.failure(failure));
      case HistoryResultUnavailable():
        break;
    }
  }

  /// Amount, method and ticket number; wraps on a narrow phone instead of
  /// overflowing the card.
  Widget _amountLine(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    return Wrap(
      spacing: Space.sm,
      runSpacing: Space.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        MoneyText(session.amountCharged!, style: textTheme.titleMedium),
        if (session.paymentMethod != null)
          Text(
            paymentMethodLabel(l10n, session.paymentMethod),
            style: textTheme.bodySmall,
          ),
        if (session.ticketNumber != null)
          Text(
            session.ticketNumber!,
            style: PlateText.styleFor(
              context,
              PlateSize.medium,
            ).copyWith(fontSize: textTheme.bodySmall?.fontSize),
          ),
      ],
    );
  }

  /// Entry time and state: the only two things that must always fit the row.
  Widget _titleRow(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: Text(
            Formatters.dateTime(session.entryTime),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        StatusChip(
          label: session.isOpen ? l10n.statusOpen : l10n.statusClosed,
          tone: session.isOpen ? StatusTone.warning : StatusTone.success,
        ),
      ],
    );
  }

  Widget _tags(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Wrap(
        spacing: Space.xs,
        runSpacing: Space.xs,
        children: [
          if (session.lotName != null)
            StatusChip(
              label: session.lotName!,
              tone: StatusTone.neutral,
              icon: Icons.location_on_outlined,
            ),
          if (session.lostTicket)
            StatusChip(
              label: l10n.lostTicket,
              tone: StatusTone.warning,
              icon: Icons.confirmation_number_outlined,
            ),
        ],
      ),
    );
  }

  /// Icon actions on their own wrapping line: up to four 48 dp targets do not
  /// fit beside the date and chips on a phone.
  Widget _actions(BuildContext context) {
    final l10n = context.l10n;
    final canInvoice =
        !session.isOpen && context.read<VehicleHistoryCubit>().canInvoice;
    final actions = [
      if (!session.isOpen && session.ticketNumber != null)
        AppIconButton(
          tooltip: l10n.actionReprintTicket,
          icon: Icons.receipt_long_outlined,
          onPressed: () => _reprint(context),
        ),
      if (canInvoice)
        AppIconButton(
          tooltip: l10n.invoicingIssue,
          icon: Icons.request_quote_outlined,
          onPressed: () => _issueInvoice(context),
        ),
      if (!session.isOpen && phone != null)
        AppIconButton(
          tooltip: l10n.vehicleSendWhatsapp,
          icon: Icons.chat_outlined,
          onPressed: () => _sendWhatsapp(context),
        ),
      if (session.isOpen)
        AppIconButton(
          tooltip: l10n.vehicleChargeAction,
          icon: Icons.point_of_sale_outlined,
          onPressed: () => onCharge(context, plate),
        ),
      if (session.isOpen && phone != null)
        AppIconButton(
          tooltip: l10n.vehicleWhatsappReadyAction,
          icon: Icons.notifications_active_outlined,
          onPressed: () => _notifyReady(context),
        ),
    ];
    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerRight,
      child: Wrap(alignment: WrapAlignment.end, children: actions),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final duration = Formatters.duration(
      l10n,
      Duration(seconds: session.durationSeconds),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: Space.sm),
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _titleRow(context),
            if (session.lotName != null || session.lostTicket) _tags(context),
            _actions(context),
            const SizedBox(height: Space.xs),
            Text(
              session.exitTime == null
                  ? '${l10n.vehicleHistoryDuration(duration)} · ${l10n.vehicleHistoryOpen}'
                  : '${Formatters.dateTime(session.exitTime!)} · ${l10n.vehicleHistoryDuration(duration)}',
              style: textTheme.bodySmall,
            ),
            if (session.amountCharged != null) ...[
              const SizedBox(height: Space.sm),
              _amountLine(context),
            ],
            if (session.photoCount > 0) ...[
              const SizedBox(height: Space.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    final loader = evidenceLoader;
                    if (loader != null) {
                      unawaited(
                        showSessionEvidence(
                          context,
                          sessionId: session.id,
                          plate: plate,
                          loader: loader,
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(l10n.vehicleEvidenceAction(session.photoCount)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
