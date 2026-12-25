import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/fare/fare_adjustment.dart';
import 'package:parking_management/core/receipt/receipt_data.dart';
import 'package:parking_management/core/receipt/receipt_labels.dart';
import 'package:parking_management/features/receipt_printing/infrastructure/system_dialog_receipt_printer.dart';

final _receipt = ReceiptData(
  kind: ReceiptKind.checkOut,
  plate: 'ABC123',
  entryTime: DateTime(2026),
  exitTime: DateTime(2026, 1, 1, 3),
  amountCharged: 12500,
  grossAmount: 20000,
  fiscalNumber: 'SETP990000001',
  fiscalType: 'pos',
  cufe: 'a1b2c3d4' * 12,
  adjustments: const [
    FareAdjustment(
      type: FareAdjustmentType.merchant,
      refId: 1,
      label: 'Restaurante La Casa Grande del Centro Comercial',
      kind: 'fixed_amount',
      amount: 5000,
    ),
  ],
);

void main() {
  test('Success: long values stay on the 80 mm paper', () async {
    final document = SystemDialogReceiptPrinter.documentOf(
      _receipt,
      null,
      null,
      ReceiptLabels.spanish,
      compress: false,
    );

    final content = latin1.decode(await document.save());
    final words = RegExp(r'\[\((.*?)\)\]\s*TJ')
        .allMatches(content)
        .map((match) => match[1]!)
        .toList();
    final starts = RegExp(r'([\d.]+) [-\d.]+ Td')
        .allMatches(content)
        .map((match) => double.parse(match[1]!))
        .toList();

    expect(words, contains(r'-$5.000'));
    // 226 points of paper: nothing starts beyond it and no word is wider.
    expect(starts.where((x) => x > 218), isEmpty);
    expect(words.where((word) => word.length > 32), isEmpty);
    expect(words.join(), contains('a1b2c3d4' * 12));
  });
}
