import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/receipt/receipt_data.dart';
import 'package:parking_management/core/receipt/receipt_labels.dart';
import 'package:parking_management/features/monthly_passes/application/monthly_passes_cubit.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass_payment.dart';
import 'package:parking_management/features/monthly_passes/presentation/monthly_passes_page.dart';
import 'package:parking_management/features/receipt_printing/application/receipt_printing.dart';
import 'package:parking_management/features/receipt_printing/domain/entities/bluetooth_printer.dart';
import 'package:parking_management/features/receipt_printing/domain/entities/print_outcome.dart';
import 'package:parking_management/features/receipt_printing/domain/ports/receipt_printer.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';

import '../../../helpers/fake_monthly_pass_repository.dart';
import '../../../helpers/fake_pass_receipts.dart';
import '../../../helpers/fake_stored_pass_payments.dart';
import '../../../helpers/fake_vehicle_repository.dart';
import '../../../helpers/test_app.dart';

void main() {
  late FakeMonthlyPassRepository repository;
  late FakePassReceipts receipts;
  late _Printer printer;

  setUp(() {
    repository = FakeMonthlyPassRepository();
    receipts = FakePassReceipts();
    printer = _Printer();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    List<MonthlyPassPayment> pending = const [],
  }) async {
    repository.pending = pending;
    await tester.pumpWidget(
      testApp(
        BlocProvider<MonthlyPassesCubit>(
          create: (_) => MonthlyPassesCubit(
            repository,
            FakeVehicleRepository(const [
              Vehicle(id: 1, plate: 'ABC123', categoryId: 1, ownerName: 'Ana'),
            ]),
            storedPayments: FakeStoredPassPayments(),
            receipts: receipts,
          ),
          child: MonthlyPassesPage(
            receiptPrinting: ReceiptPrinting(
              printer: printer,
              scanner: _NoBluetooth(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The receipt is taller than the screen of the tests.
  Future<void> press(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> collect(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Cobrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
  }

  final title = find.text('RECIBO DE MENSUALIDAD');
  final reprint = find.byKey(const Key('pass_receipt_1'));

  testWidgets('Success: a collected payment shows its receipt and prints it', (
    tester,
  ) async {
    await pumpPage(tester, pending: [samplePayment]);
    expect(reprint, findsNothing, reason: 'it is not paid yet');

    await collect(tester);

    expect(title, findsOneWidget);
    expect(find.text('01/01/2026 - 31/01/2026'), findsOneWidget);
    expect(find.text('Luis Admin'), findsOneWidget);
    await press(tester, find.text('Imprimir'));
    await press(tester, find.text('Impresora del sistema (PDF)'));
    expect(printer.printed.single.plate, 'ABC123');
    expect(printer.printed.single.pass?.paymentNumber, 7);
    expect(printer.printed.single.pass?.holder, 'Ana');
  });

  testWidgets('Success: an earlier payment is reprinted from its pass', (
    tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(reprint);
    await tester.pumpAndSettle();

    expect(receipts.asked, [1]);
    expect(title, findsOneWidget);
    expect(repository.paid, isEmpty);
  });

  testWidgets('Success: a refused retry opens what had been stored', (
    tester,
  ) async {
    await pumpPage(tester, pending: [samplePayment]);
    repository.writeError = const ValidationFailure(
      'paid',
      'PaymentAlreadyProcessedError',
    );
    await collect(tester);
    expect(title, findsNothing, reason: 'the dialog explains it first');

    await tester.tap(find.byKey(const Key('already_stored_receipt')));
    await tester.pumpAndSettle();

    expect(title, findsOneWidget);
  });

  testWidgets('Failure: an older server still gives the first receipt', (
    tester,
  ) async {
    receipts.error = const ValidationFailure(
      '',
      'PassReceiptUnavailableError',
    );
    await pumpPage(tester, pending: [samplePayment]);

    await collect(tester);
    expect(title, findsOneWidget);
    expect(find.text('01/01/2026 - 31/01/2026'), findsOneWidget);
    await press(tester, find.text('Cerrar'));

    await press(tester, reprint);
    expect(title, findsNothing);
    expect(
      find.text(
        'El servidor aún no permite reimprimir este recibo. '
        'Pide que lo actualicen.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Security: a refused payment gives no receipt', (tester) async {
    await pumpPage(tester, pending: [samplePayment]);
    repository.writeError = const ValidationFailure('', 'AdminRequiredError');

    await collect(tester);

    expect(title, findsNothing);
    expect(receipts.asked, isEmpty);
  });

  testWidgets('A11y: the button names the plate', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    expect(
      find.bySemanticsLabel('Ver el recibo de pago de ABC123'),
      findsOneWidget,
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  });
}

class _Printer implements ReceiptPrinter {
  final printed = <ReceiptData>[];

  @override
  Future<void> printPdf(ReceiptData data, ReceiptLabels labels) async =>
      printed.add(data);
}

class _NoBluetooth implements BluetoothPrinterScanner {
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
