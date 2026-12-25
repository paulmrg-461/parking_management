import 'package:intl/intl.dart';

import 'receipt_data.dart';

/// Texts of a monthly pass receipt, on screen or on paper.
class PassReceiptLabels {
  const PassReceiptLabels({
    required this.title,
    required this.plate,
    required this.holder,
    required this.period,
    required this.charge,
    required this.paidAt,
    required this.method,
    required this.number,
    required this.registeredBy,
    required this.voided,
    required this.paymentMethod,
  });

  final String title;
  final String plate;
  final String holder;
  final String period;

  /// Due date of the charge, when its period is unknown.
  final String charge;
  final String paidAt;
  final String method;
  final String number;
  final String registeredBy;
  final String voided;

  /// Localizes a wire value such as `cash`.
  final String Function(String method) paymentMethod;
}

typedef PassReceiptLine = ({String label, String value});

/// The rows of a pass receipt, the same on screen, PDF and thermal paper. The
/// dates are printed as they come: they already are in the lot's time zone.
List<PassReceiptLine> passReceiptLines(
  ReceiptData data,
  PassReceiptLabels labels,
) {
  final pass = data.pass!;
  return [
    (label: labels.plate, value: data.plate),
    if (pass.holder case final holder? when holder.trim().isNotEmpty)
      (label: labels.holder, value: holder.trim()),
    ?_periodLine(pass, labels),
    (label: labels.paidAt, value: _paidAt.format(data.entryTime)),
    (label: labels.method, value: labels.paymentMethod(data.paymentMethod!)),
    (label: labels.number, value: '${pass.paymentNumber}'),
    if (pass.registeredBy case final name?)
      (label: labels.registeredBy, value: name),
  ];
}

PassReceiptLine? _periodLine(
  PassReceiptDetails pass,
  PassReceiptLabels labels,
) {
  if (pass.period case (:final start, :final end)) {
    return (
      label: labels.period,
      value: '${_day.format(start)} - ${_day.format(end)}',
    );
  }
  final due = pass.dueDate;
  return due == null ? null : (label: labels.charge, value: _day.format(due));
}

final _day = DateFormat('dd/MM/yyyy', 'en');
final _paidAt = DateFormat('dd/MM/yyyy HH:mm:ss', 'en');
