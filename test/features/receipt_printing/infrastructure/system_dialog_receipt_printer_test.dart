import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/receipt/receipt_data.dart';
import 'package:parking_management/core/receipt/receipt_labels.dart';
import 'package:parking_management/features/receipt_printing/infrastructure/system_dialog_receipt_printer.dart';
import 'package:parking_management/features/settings/domain/entities/parking_settings.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:printing/src/interface.dart';

import '../../../helpers/fake_settings_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String> printed({bool voided = false, String? holder}) async {
    final platform = _CapturingPrinter();
    PrintingPlatform.instance = platform;
    final settings = FakeParkingSettingsRepository()
      ..cached = const ParkingSettings(name: 'Central', address: 'Cra 7');
    await SystemDialogReceiptPrinter(settings).printPdf(
      ReceiptData.passPayment(
        plate: 'ABC123',
        paidAt: DateTime.utc(2026, 1, 2, 22, 30),
        amount: 100000,
        method: 'cash',
        pass: PassReceiptDetails(
          paymentNumber: 7,
          holder: holder,
          period: (start: DateTime(2026, 1, 1), end: DateTime(2026, 1, 31)),
          voided: voided,
        ),
      ),
      ReceiptLabels.spanish,
    );
    return _textOf(platform.document!);
  }

  test('Success: a pass receipt has the lot, period and amount', () async {
    final text = await printed();

    expect(text, contains('Central'));
    expect(text, contains('RECIBO DE MENSUALIDAD'));
    expect(text, contains('01/01/2026 - 31/01/2026'));
    expect(text, contains(r'$100.000'));
    expect(text, contains('Cra 7'));
    expect(text, isNot(contains('ANULADO')));
  });

  test('Failure: a voided payment says it, a long name still fits', () async {
    final text = await printed(
      voided: true,
      holder: 'Maria Fernanda de los Angeles Rodriguez Santamaria',
    );

    expect(text, contains('PAGO ANULADO'));
    expect(text, contains('Santamaria'));
  });

  test('Security: it does not read as an entry ticket or an invoice', () async {
    final text = await printed();

    expect(text, isNot(contains('Entrada')));
    expect(text, isNot(contains('FACTURA')));
    expect(text, isNot(contains('CUFE')));
  });
}

class _CapturingPrinter extends PrintingPlatform {
  Uint8List? document;

  @override
  Future<bool> layoutPdf(
    Printer? printer,
    LayoutCallback onLayout,
    String name,
    PdfPageFormat format,
    bool dynamicLayout,
    bool usePrinterSettings,
    OutputType outputType,
    bool forceCustomPrintPaper,
    bool windowsModernDialog,
  ) async {
    document = await onLayout(format);
    return true;
  }

  /// The rest of the platform is not part of printing a receipt.
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The words of the compressed page streams, joined by spaces.
String _textOf(Uint8List pdf) {
  final raw = latin1.decode(pdf);
  final text = StringBuffer();
  for (final stream in RegExp(
    r'stream\r?\n(.*?)\r?\nendstream',
    dotAll: true,
  ).allMatches(raw)) {
    final List<int> content;
    try {
      content = zlib.decode(latin1.encode(stream.group(1)!));
    } on FormatException {
      continue;
    }
    for (final word in RegExp(
      r'\[?\(((?:\\.|[^\\)])*)\)',
    ).allMatches(latin1.decode(content))) {
      text.write('${word.group(1)} ');
    }
  }
  return text.toString();
}
