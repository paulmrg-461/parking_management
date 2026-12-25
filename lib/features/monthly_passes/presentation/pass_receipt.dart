import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/widgets/receipt_card.dart';
import '../../auth/application/auth_cubit.dart';
import '../../receipt_printing/application/receipt_printing.dart';
import '../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../domain/entities/pass_receipt.dart';

ReceiptData passReceiptData(PassReceipt receipt) => ReceiptData.passPayment(
  plate: receipt.plate,
  paidAt: receipt.paidAt,
  amount: receipt.amount,
  method: receipt.paymentMethod,
  pass: PassReceiptDetails(
    paymentNumber: receipt.paymentId,
    holder: receipt.holder,
    period: receipt.period,
    dueDate: receipt.dueDate,
    registeredBy: receipt.registeredBy,
    voided: receipt.voided,
  ),
);

/// The receipt of a pass payment, with the same printing the check-out has.
Future<void> showPassReceipt(
  BuildContext context,
  PassReceipt receipt, {
  ReceiptPrinting? printing,
}) {
  final data = passReceiptData(receipt);
  return showReceipt(
    context,
    data,
    onPrint: printing == null
        ? null
        : () => showReceiptPrintSheet(context, data, printing: printing),
  );
}

/// Name of whoever is collecting, for a server that does not tell it.
String? signedInName(BuildContext context) {
  try {
    final state = context.read<AuthCubit>().state;
    return state is AuthAuthenticated ? state.session.user.displayName : null;
  } on ProviderNotFoundException {
    return null;
  }
}
