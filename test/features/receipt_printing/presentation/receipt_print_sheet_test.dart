import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/receipt/receipt_data.dart';
import 'package:parking_management/core/receipt/receipt_labels.dart';
import 'package:parking_management/features/receipt_printing/domain/entities/bluetooth_printer.dart';
import 'package:parking_management/features/receipt_printing/domain/entities/print_outcome.dart';
import 'package:parking_management/features/receipt_printing/domain/ports/receipt_printer.dart';
import 'package:parking_management/features/receipt_printing/presentation/receipt_print_sheet.dart';

import '../../../helpers/test_app.dart';

class _NoScanner implements BluetoothPrinterScanner {
  @override
  Stream<List<BluetoothPrinter>> get results => const Stream.empty();

  @override
  Stream<bool> get isScanning => const Stream.empty();

  @override
  Future<void> startScan() async {}

  @override
  Future<void> stopScan() async {}

  @override
  Future<PrintOutcome> print(
    BluetoothPrinter printer,
    ReceiptData data,
    ReceiptLabels labels,
  ) async => PrintOutcome.failed;
}

class _BrokenPrinter implements ReceiptPrinter {
  @override
  Future<void> printPdf(ReceiptData data, ReceiptLabels labels) =>
      throw StateError('no print service');
}

void main() {
  testWidgets('Failure: a print that cannot start says so and stays open', (
    tester,
  ) async {
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: ReceiptPrintSheet(
            data: ReceiptData(
              kind: ReceiptKind.checkIn,
              plate: 'ABC123',
              entryTime: DateTime(2026),
            ),
            printer: _BrokenPrinter(),
            scanner: _NoScanner(),
          ),
        ),
      ),
    );

    await tester.tap(find.byIcon(Icons.print));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.byIcon(Icons.print), findsOneWidget);
  });
}
