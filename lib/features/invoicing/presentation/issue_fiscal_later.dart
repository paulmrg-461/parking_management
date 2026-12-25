import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../domain/entities/fiscal_outcome.dart';
import 'fiscal_notice_controller.dart';
import 'widgets/fiscal_customer_form.dart';
import 'widgets/fiscal_notice.dart';

/// Issues the document of an earlier payment: asks for the customer, sends it
/// and says how it went. Cancelling the form sends nothing.
Future<void> issueFiscalLater(
  BuildContext context, {
  required FiscalRequest request,
  required Future<FiscalOutcome> Function(FiscalRequest request) send,
}) async {
  // The row that was tapped may leave the list meanwhile.
  final navigator = Navigator.of(context);
  final choice = await showFiscalCustomerDialog(
    context,
    config: request.config,
  );
  if (choice == null) {
    return;
  }
  final outcome = await send(request.copyWith(customer: choice.customer));
  if (!navigator.mounted) {
    return;
  }
  final controller = FiscalNoticeController(outcome, send: send);
  if (controller.visible) {
    await showFiscalNotice(
      navigator.context,
      controller,
      title: navigator.context.l10n.fiscalNoticeTitle,
    );
  } else if (outcome.document case final document?) {
    showInfoSnack(
      navigator.context,
      navigator.context.l10n.invoicingIssued(document.fullNumber),
    );
  }
}
