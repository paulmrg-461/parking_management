import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/receipt/pass_receipt_lines.dart';
import 'package:parking_management/core/receipt/receipt_data.dart';
import 'package:parking_management/core/receipt/receipt_labels.dart';

ReceiptData _receipt(PassReceiptDetails pass, {String method = 'cash'}) =>
    ReceiptData.passPayment(
      plate: 'ABC123',
      paidAt: DateTime.utc(2026, 1, 2, 22, 30),
      amount: 100000,
      method: method,
      pass: pass,
    );

Map<String, String> _lines(ReceiptData data) => {
  for (final line in passReceiptLines(data, ReceiptLabels.spanish.pass))
    line.label: line.value,
};

void main() {
  test('Success: says what was paid, for when, how and by whom', () {
    final data = _receipt(
      PassReceiptDetails(
        paymentNumber: 7,
        holder: 'Ana Ruiz',
        period: (start: DateTime(2026, 1, 1), end: DateTime(2026, 1, 31)),
        registeredBy: 'Luis',
      ),
    );

    expect(_lines(data), {
      'Placa': 'ABC123',
      'Titular': 'Ana Ruiz',
      'Periodo': '01/01/2026 - 31/01/2026',
      // The lot's own time, whatever the zone of this device.
      'Fecha de pago': '02/01/2026 22:30:00',
      'Pago': 'Efectivo',
      'Pago No.': '7',
      'Registrado por': 'Luis',
    });
  });

  test('Failure: an unknown period shows the due date instead', () {
    final data = _receipt(
      PassReceiptDetails(paymentNumber: 7, dueDate: DateTime(2026, 1, 1)),
      method: 'online',
    );

    expect(_lines(data), {
      'Placa': 'ABC123',
      'Fecha del cobro': '01/01/2026',
      'Fecha de pago': '02/01/2026 22:30:00',
      'Pago': 'En linea',
      'Pago No.': '7',
    });
  });

  test('Security: no printed label reads as an invoice', () {
    for (final labels in [ReceiptLabels.spanish, ReceiptLabels.english]) {
      final pass = labels.pass;
      final all = [
        pass.title,
        pass.voided,
        pass.number,
        pass.charge,
      ].join(' ').toLowerCase();
      expect(all, isNot(contains('factura')));
      expect(all, isNot(contains('invoice')));
      expect(all, isNot(contains('cufe')));
      expect(all.codeUnits.every((unit) => unit < 128), isTrue);
    }
  });
}
