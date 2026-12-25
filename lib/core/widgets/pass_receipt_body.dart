import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../receipt/pass_receipt_lines.dart';
import '../receipt/payment_method.dart';
import '../theme/tokens.dart';
import 'receipt_card.dart';

/// The rows of a monthly pass receipt on screen, the same the paper has.
class PassReceiptBody extends StatelessWidget {
  const PassReceiptBody({super.key, required this.data});

  final ReceiptData data;

  @override
  Widget build(BuildContext context) {
    final labels = _labels(context.l10n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.pass!.voided) _VoidedBanner(labels.voided),
        for (final line in passReceiptLines(data, labels))
          ReceiptRow(label: line.label, value: line.value),
        ReceiptAmount(
          amount: data.amountCharged!,
          label: context.l10n.receiptAmount,
        ),
      ],
    );
  }

  static PassReceiptLabels _labels(AppLocalizations l10n) => PassReceiptLabels(
    title: l10n.passReceiptTitle,
    plate: l10n.passReceiptPlate,
    holder: l10n.passReceiptHolder,
    period: l10n.passReceiptPeriod,
    charge: l10n.passReceiptCharge,
    paidAt: l10n.passReceiptPaidAt,
    method: l10n.receiptPayment,
    number: l10n.passReceiptNumber,
    registeredBy: l10n.passReceiptRegisteredBy,
    voided: l10n.passReceiptVoided,
    paymentMethod: (method) => paymentMethodLabel(l10n, method),
  );
}

class _VoidedBanner extends StatelessWidget {
  const _VoidedBanner(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('pass_receipt_voided'),
      margin: const EdgeInsets.only(bottom: Space.sm),
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.onErrorContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
