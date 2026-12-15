import '../domain/ports/receipt_printer.dart';

/// Printing adapters grouped for the receipt print sheet. Presentation takes
/// this from the router instead of resolving the ports from a locator.
class ReceiptPrinting {
  const ReceiptPrinting({required this.printer, required this.scanner});

  final ReceiptPrinter printer;
  final BluetoothPrinterScanner scanner;
}
