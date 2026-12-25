import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/receipt/receipt_data.dart';
import 'package:parking_management/core/receipt/receipt_labels.dart';
import 'package:parking_management/features/receipt_printing/infrastructure/esc_pos_generator.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';

String _decode(List<int> bytes) =>
    String.fromCharCodes(bytes.where((b) => b >= 0x20 && b < 0x7F));

const _configured = ParkingSettings(
  name: 'Parqueadero Central',
  address: 'Cra 7 # 12-34',
  schedule: 'Lun a Dom 6am-10pm',
  phone: '+57 300 111 2233',
);

final _checkOut = ReceiptData(
  kind: ReceiptKind.checkOut,
  plate: 'ABC123',
  entryTime: DateTime(2026, 1, 1, 8, 30),
  exitTime: DateTime(2026, 1, 1, 11, 45),
  amountCharged: 12500,
  ticketNumber: 'TCK-000042',
);

bool _contains(List<int> bytes, List<int> needle) {
  for (var i = 0; i + needle.length <= bytes.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (bytes[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) {
      return true;
    }
  }
  return false;
}

const _qrPrint = [0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30];

void main() {
  test('Success: configured name and contact footer replace the literal', () {
    final bytes = const EscPosGenerator().build(_checkOut, _configured);

    final text = _decode(bytes);
    expect(text, contains('Parqueadero Central'));
    expect(text, contains('Cra 7 # 12-34'));
    expect(text, contains('Lun a Dom 6am-10pm'));
    expect(text, contains('+57 300 111 2233'));
    expect(text, isNot(contains('PARQUEADERO')));
    expect(text, contains('ABC123'));
    expect(text, contains('3 h 15 min'));
    expect(text, contains('12.500'));
    expect(text, contains('TCK-000042'));
  });

  test('Success: check-in receipt omits the amount and includes photos', () {
    final bytes = const EscPosGenerator().build(
      ReceiptData(
        kind: ReceiptKind.checkIn,
        plate: 'XYZ999',
        entryTime: DateTime(2026, 1, 1, 9, 0),
        photoCount: 2,
      ),
      _configured,
    );

    final text = _decode(bytes);
    expect(text, contains('XYZ999'));
    expect(text, contains('Fotos: 2'));
    expect(text, isNot(contains('Total')));
  });

  test('Failure: no cached settings falls back to PARQUEADERO and prints', () {
    final bytes = const EscPosGenerator().build(_checkOut, null);

    expect(bytes, isNotEmpty);
    final text = _decode(bytes);
    expect(text, contains('PARQUEADERO'));
    expect(text, contains('ABC123'));
    expect(text, contains('12.500'));
  });

  test('Security: pending-sync receipt never prints the amount or ticket', () {
    final bytes = const EscPosGenerator().build(
      ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        exitTime: DateTime(2026, 1, 1, 9, 30),
        amountCharged: 8000,
        ticketNumber: 'TCK-000043',
        pendingSync: true,
      ),
      _configured,
    );

    final text = _decode(bytes);
    expect(text, contains('PENDIENTE DE SINCRONIZAR'));
    expect(text, isNot(contains('8.000')));
    expect(text, isNot(contains('Total')));
    expect(text, isNot(contains('TCK-000043')));
  });

  test('Success: a feedback URL prints its own QR and caption', () {
    final bytes = const EscPosGenerator().build(
      ReceiptData(
        kind: ReceiptKind.checkOut,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        exitTime: DateTime(2026, 1, 1, 9, 30),
        amountCharged: 8000,
        feedbackUrl: 'https://app.test/feedback?session=7&plate=ABC123',
      ),
      _configured,
    );

    final text = _decode(bytes);
    expect(text, contains('Califica tu visita'));
    expect(text, contains('/feedback?session=7&plate=ABC123'));
    expect(_contains(bytes, _qrPrint), isTrue);
  });

  test('Failure: without a feedback URL the caption is absent', () {
    final bytes = const EscPosGenerator().build(_checkOut, _configured);

    expect(_decode(bytes), isNot(contains('Califica tu visita')));
  });

  test('Success: English labels print a fully translated receipt', () {
    final bytes = const EscPosGenerator().build(
      _checkOut,
      _configured,
      ReceiptLabels.english,
    );

    final text = _decode(bytes);
    expect(text, contains('CHECK-OUT RECEIPT'));
    expect(text, contains('Plate: ABC123'));
    expect(text, contains('Duration: 3 h 15 min'));
    expect(text, contains('Thank you for your visit'));
    expect(text, isNot(contains('RECIBO DE SALIDA')));
  });

  test('Security: labels never emit characters the printer cannot encode', () {
    for (final labels in [ReceiptLabels.spanish, ReceiptLabels.english]) {
      final bytes = const EscPosGenerator().build(_checkOut, null, labels);
      expect(bytes, isNotEmpty);
      expect(bytes.every((b) => b <= 0xFF), isTrue);
    }
  });

  test('Success: the entry receipt prints the exit QR with the plate', () {
    final bytes = const EscPosGenerator().build(
      ReceiptData(
        kind: ReceiptKind.checkIn,
        plate: 'ABC123',
        entryTime: DateTime(2026, 1, 1, 8, 30),
        photoCount: 1,
      ),
      _configured,
    );

    expect(_contains(bytes, _qrPrint), isTrue);
    expect(_decode(bytes), contains('Presente este codigo al salir'));
  });

  test('Security: check-out receipts carry no exit QR', () {
    final bytes = const EscPosGenerator().build(_checkOut, _configured);

    expect(_contains(bytes, _qrPrint), isFalse);
  });

  test('Success: a paid-online receipt prints the paid row in ASCII', () {
    final data = ReceiptData(
      kind: ReceiptKind.checkOut,
      plate: 'ABC123',
      entryTime: DateTime(2026, 1, 1, 8, 30),
      exitTime: DateTime(2026, 1, 1, 11, 45),
      amountCharged: 12500,
      paymentMethod: 'online',
      onlinePaidAmount: 12500,
      ticketNumber: 'TCK-000042',
    );
    for (final labels in [ReceiptLabels.spanish, ReceiptLabels.english]) {
      final text = _decode(
        const EscPosGenerator().build(data, _configured, labels),
      );
      expect(text, contains(labels.onlinePaid));
      expect(text, contains(labels.paymentMethod('online', null)));
      // Thermal printers run on CP437: the label must stay ASCII.
      expect(labels.onlinePaid.codeUnits.every((unit) => unit < 128), isTrue);
      expect(
        labels.paymentMethod('online', null).codeUnits.every((unit) => unit < 128),
        isTrue,
      );
    }
  });

  test('thermal output contains the loyalty progress line', () {
    final data = ReceiptData(
      kind: ReceiptKind.checkIn,
      plate: 'ABC123',
      entryTime: DateTime(2026, 1, 1, 8, 30),
      loyaltyVisits: 3,
      loyaltyRequired: 5,
    );
    final text = _decode(const EscPosGenerator().build(data, _configured));
    expect(text, contains('Visita 4 de 5'));
  });

  test('Security: a pending sync receipt prints no loyalty line', () {
    final data = ReceiptData(
      kind: ReceiptKind.checkIn,
      plate: 'ABC123',
      entryTime: DateTime(2026, 1, 1, 8, 30),
      loyaltyVisits: 3,
      loyaltyRequired: 5,
      pendingSync: true,
    );
    final text = _decode(const EscPosGenerator().build(data, _configured));
    expect(text, isNot(contains('Visita 4 de 5')));
  });

  test('thermal output contains the fiscal number and CUFE', () {
    final data = ReceiptData(
      kind: ReceiptKind.checkOut,
      plate: 'ABC123',
      entryTime: DateTime(2026, 1, 1, 8, 30),
      exitTime: DateTime(2026, 1, 1, 10, 30),
      amountCharged: 11900,
      fiscalNumber: 'SETP7',
      fiscalType: 'pos',
      cufe: 'CUFE-7',
    );
    final text = _decode(const EscPosGenerator().build(data, _configured));
    expect(text, contains('SETP7'));
    expect(text, contains('CUFE-7'));
    expect(text, contains('DOCUMENTO EQUIVALENTE POS'));
  });

  test('thermal output omits the fiscal block without a document', () {
    final text = _decode(const EscPosGenerator().build(_checkOut, _configured));
    expect(text, isNot(contains('DOCUMENTO EQUIVALENTE POS')));
  });

  group('a monthly pass payment', () {
    ReceiptData receipt({bool voided = false}) => ReceiptData.passPayment(
      plate: 'ABC123',
      paidAt: DateTime.utc(2026, 1, 2, 22, 30),
      amount: 100000,
      method: 'transfer',
      pass: PassReceiptDetails(
        paymentNumber: 7,
        period: (start: DateTime(2026, 1, 1), end: DateTime(2026, 1, 31)),
        voided: voided,
      ),
    );

    test('Success: prints the lot, the period and the amount', () {
      final bytes = const EscPosGenerator().build(receipt(), _configured);

      final text = _decode(bytes);
      expect(text, contains('Parqueadero Central'));
      expect(text, contains('RECIBO DE MENSUALIDAD'));
      expect(text, contains('Periodo: 01/01/2026 - 31/01/2026'));
      expect(text, contains('Pago: Transferencia'));
      expect(text, contains('Pago No.: 7'));
      expect(text, contains(r'Total: $100.000'));
      expect(text, contains('+57 300 111 2233'));
      expect(text, isNot(contains('ANULADO')));
    });

    test('Failure: a voided one says it', () {
      final bytes = const EscPosGenerator().build(
        receipt(voided: true),
        _configured,
      );

      expect(_decode(bytes), contains('PAGO ANULADO'));
    });

    test('Security: it is no ticket and no invoice', () {
      final bytes = const EscPosGenerator().build(receipt(), _configured);

      final text = _decode(bytes);
      expect(_contains(bytes, _qrPrint), isFalse);
      expect(text, isNot(contains('Entrada')));
      expect(text, isNot(contains('FACTURA')));
      expect(text, isNot(contains('CUFE')));
    });
  });

  test('Success: only characters every printer has reach the paper', () {
    final bytes = const EscPosGenerator().build(
      _checkOut,
      const ParkingSettings(
        name: 'Parqueadero Peñón',
        address: 'Bogotá · Calle 10 “B”',
        schedule: 'Sábado–Domingo 6am',
      ),
    );

    // Printers start in code page 437, where the Latin-1 byte of "ñ" is "±".
    expect(bytes.where((byte) => byte >= 0x80), isEmpty);
    final text = _decode(bytes);
    expect(text, contains('Parqueadero Penon'));
    expect(text, contains('Bogota - Calle 10 "B"'));
    expect(text, contains('Sabado-Domingo 6am'));
  });
}
