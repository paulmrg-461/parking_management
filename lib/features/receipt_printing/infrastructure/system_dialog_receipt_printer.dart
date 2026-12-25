import 'dart:math' as math;
import 'dart:typed_data';

import 'package:barcode/barcode.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../core/fare/fare_adjustment.dart';
import '../../../core/receipt/pass_receipt_lines.dart';
import '../../../core/receipt/receipt_data.dart';
import '../../../core/receipt/receipt_labels.dart';
import '../../../core/utils/cop_formatter.dart';
import '../../settings/domain/entities/parking_settings.dart';
import '../../settings/domain/repositories/parking_settings_repository.dart';
import '../domain/ports/receipt_printer.dart';

/// Prints a receipt through the OS print/share dialog by rendering it to a
/// PDF (works on Android and web). The operator can then pick a system
/// printer or save the PDF. Identity comes from the cached settings so an
/// offline print still renders the configured brand (or `PARQUEADERO`).
class SystemDialogReceiptPrinter implements ReceiptPrinter {
  SystemDialogReceiptPrinter(this._settings);

  final ParkingSettingsRepository _settings;

  @override
  Future<void> printPdf(ReceiptData data, ReceiptLabels labels) async {
    final settings = await _cachedSettings();
    final logo = await _cachedLogo(settings);
    final document = documentOf(data, settings, logo, labels);
    await Printing.layoutPdf(
      name: 'recibo-${data.plate}',
      onLayout: (format) async => document.save(),
    );
  }

  @visibleForTesting
  static pw.Document documentOf(
    ReceiptData data,
    ParkingSettings? settings,
    Uint8List? logo,
    ReceiptLabels labels, {
    bool compress = true,
  }) => pw.Document(compress: compress)
    ..addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(8),
        build: (context) => data.pass == null
            ? _build(context, data, settings, logo, labels)
            : _passPayment(data, settings, logo, labels),
      ),
    );

  Future<ParkingSettings?> _cachedSettings() async {
    try {
      return await _settings.loadCached();
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _cachedLogo(ParkingSettings? settings) async {
    if (settings == null || settings.logoVersion == 0) {
      return null;
    }
    try {
      return await _settings.loadLogo(settings.logoVersion);
    } catch (_) {
      return null;
    }
  }

  static pw.Widget _build(
    pw.Context context,
    ReceiptData data,
    ParkingSettings? settings,
    Uint8List? logo,
    ReceiptLabels labels,
  ) {
    const bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _title(logo, settings),
        pw.Text(
          data.isCheckOut ? labels.checkOutTitle : labels.checkInTitle,
          textAlign: pw.TextAlign.center,
        ),
        pw.SizedBox(height: 8),
        pw.Text(data.plate, textAlign: pw.TextAlign.center, style: bold),
        pw.SizedBox(height: 8),
        pw.Divider(),
        _row(context, labels.plate, data.plate),
        _row(context, labels.entry, _dateTime(data.entryTime)),
        if (data.isCheckOut && data.exitTime != null) ...[
          _row(context, labels.exit, _dateTime(data.exitTime!)),
          _row(
            context,
            labels.duration,
            _duration(data.exitTime!.difference(data.entryTime)),
          ),
        ] else if (data.photoCount != null)
          _row(context, labels.photos, '${data.photoCount}'),
        if (data.isCheckOut && !data.pendingSync && data.pricingLabel != null)
          _row(context, labels.pricingRule, data.pricingLabel!),
        if (!data.pendingSync && data.loyaltyRequired != null)
          _row(
            context,
            '',
            data.loyaltyRewardEarned
                ? labels.loyaltyRewardEarned
                : labels.loyaltyVisit(
                    (data.loyaltyVisits ?? 0) + 1,
                    data.loyaltyRequired!,
                  ),
          ),
        if (data.isCheckOut && !data.pendingSync && data.grossAmount != null) ...[
          _row(context, labels.gross, CopFormatter.format(data.grossAmount!)),
          for (final line in data.adjustments)
            _row(
              context,
              line.type == FareAdjustmentType.reward
                  ? labels.loyaltyReward
                  : '${labels.benefit} ${line.label}',
              '-${CopFormatter.format(line.amount)}',
            ),
        ],
        if (data.pendingSync)
          pw.Text(labels.pendingSync, textAlign: pw.TextAlign.center)
        else if (data.isCheckOut && data.amountCharged != null) ...[
          pw.Divider(),
          _row(
            context,
            labels.total,
            CopFormatter.format(data.amountCharged!),
            bold: true,
          ),
        ],
        if (data.isCheckOut && !data.pendingSync && data.discountAmount > 0)
          _row(
            context,
            labels.discount,
            '-${CopFormatter.format(data.discountAmount)}',
          ),
        if (data.isCheckOut && !data.pendingSync && data.paymentMethod != null)
          _row(
            context,
            labels.payment,
            labels.paymentMethod(data.paymentMethod!, data.cardType),
          ),
        if (data.isCheckOut && !data.pendingSync && data.onlinePaidAmount > 0)
          _row(
            context,
            labels.onlinePaid,
            CopFormatter.format(data.onlinePaidAmount),
          ),
        if (data.isCheckOut && !data.pendingSync && data.cashReceived != null)
          _row(
            context,
            labels.received,
            CopFormatter.format(data.cashReceived!),
          ),
        if (data.isCheckOut && !data.pendingSync && data.cashChange != null)
          _row(context, labels.change, CopFormatter.format(data.cashChange!)),
        if (data.isCheckOut && !data.pendingSync && data.ticketNumber != null)
          _row(context, labels.ticket, data.ticketNumber!),
        if (data.isCheckOut &&
            (data.fiscalNumber != null || data.fiscalPending)) ...[
          pw.Divider(),
          pw.Text(
            data.fiscalType == 'invoice'
                ? labels.fiscalInvoice
                : labels.fiscalPos,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          ),
          if (data.fiscalNumber != null)
            _row(context, labels.ticket, data.fiscalNumber!),
          if (data.cufe != null) ...[
            pw.Text(labels.cufeLabel, textAlign: pw.TextAlign.center),
            // 96 characters without a space: broken by hand, or it is cut.
            for (final part in _inParts(data.cufe!, 32))
              pw.Text(
                part,
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9),
              ),
          ],
          if (data.fiscalPending)
            pw.Text(
              labels.fiscalPendingLabel,
              textAlign: pw.TextAlign.center,
            ),
          if (data.fiscalQr != null)
            pw.Center(
              child: pw.BarcodeWidget(
                barcode: Barcode.qrCode(),
                data: data.fiscalQr!,
                width: 72,
                height: 72,
              ),
            ),
        ],
        pw.Divider(),
        if (!data.isCheckOut) ...[
          pw.SizedBox(height: 8),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: Barcode.qrCode(),
              data: data.plate,
              width: 140,
              height: 140,
            ),
          ),
          pw.Text(
            labels.scanHint,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8),
          ),
        ],
        if (data.evidenceUrl != null) ...[
          pw.SizedBox(height: 10),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: Barcode.qrCode(),
              data: data.evidenceUrl!,
              width: 70,
              height: 70,
            ),
          ),
          pw.Text(
            labels.evidenceHint,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 7),
          ),
        ],
        if (data.feedbackUrl != null) ...[
          pw.SizedBox(height: 10),
          pw.Center(
            child: pw.BarcodeWidget(
              barcode: Barcode.qrCode(),
              data: data.feedbackUrl!,
              width: 70,
              height: 70,
            ),
          ),
          pw.Text(
            labels.feedbackHint,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 7),
          ),
        ],
        ..._closing(settings, labels),
      ],
    );
  }

  static pw.Widget _passPayment(
    ReceiptData data,
    ParkingSettings? settings,
    Uint8List? logo,
    ReceiptLabels labels,
  ) {
    const bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
    final pass = labels.pass;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _title(logo, settings),
        pw.Text(pass.title, textAlign: pw.TextAlign.center),
        if (data.pass!.voided)
          pw.Text(pass.voided, textAlign: pw.TextAlign.center, style: bold),
        pw.Divider(),
        for (final line in passReceiptLines(data, pass)) _wrappedRow(line),
        pw.Divider(),
        _wrappedRow((
          label: labels.total,
          value: CopFormatter.format(data.amountCharged!),
        ), style: bold),
        pw.Divider(),
        ..._closing(settings, labels),
      ],
    );
  }

  /// A holder's name can be longer than the paper is wide.
  static pw.Widget _wrappedRow(PassReceiptLine line, {pw.TextStyle? style}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(line.label),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: pw.Text(
                line.value,
                textAlign: pw.TextAlign.right,
                style: style,
              ),
            ),
          ],
        ),
      );

  static List<pw.Widget> _closing(ParkingSettings? settings, ReceiptLabels labels) => [
    pw.SizedBox(height: 8),
    pw.Text(
      '${labels.generatedOn} ${_dateTime(DateTime.now())}',
      textAlign: pw.TextAlign.center,
    ),
    pw.Text(labels.thanks, textAlign: pw.TextAlign.center),
    ..._footer(settings),
  ];

  static pw.Widget _title(Uint8List? logo, ParkingSettings? settings) {
    const bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
    return pw.Column(
      children: [
        if (logo != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.SizedBox(
              width: 48,
              height: 48,
              child: pw.Image(pw.MemoryImage(logo), fit: pw.BoxFit.contain),
            ),
          ),
        pw.Text(_header(settings), textAlign: pw.TextAlign.center, style: bold),
      ],
    );
  }

  static String _header(ParkingSettings? settings) {
    final name = settings?.name.trim() ?? '';
    return name.isEmpty ? 'PARQUEADERO' : name;
  }

  static List<pw.Widget> _footer(ParkingSettings? settings) {
    if (settings == null) {
      return const [];
    }
    final lines = [
      settings.address,
      settings.schedule,
      settings.phone,
    ].map((line) => line.trim()).where((line) => line.isNotEmpty);
    return [
      for (final line in lines) pw.Text(line, textAlign: pw.TextAlign.center),
    ];
  }

  static pw.Widget _row(
    pw.Context context,
    String label,
    String value, {
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        // A long label wraps instead of pushing the amount off the paper.
        children: [
          pw.Flexible(child: pw.Text(label)),
          pw.SizedBox(width: 8),
          pw.Text(
            value,
            style: bold
                ? const pw.TextStyle(fontWeight: pw.FontWeight.bold)
                : null,
          ),
        ],
      ),
    );
  }

  static List<String> _inParts(String text, int size) => [
    for (var i = 0; i < text.length; i += size)
      text.substring(i, math.min(i + size, text.length)),
  ];

  static String _dateTime(DateTime value) {
    final l = value.toLocal();
    return '${_two(l.day)}/${_two(l.month)}/${l.year} '
        '${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
  }

  static String _duration(Duration value) {
    final minutes = value.isNegative ? 0 : value.inMinutes;
    return '${minutes ~/ 60} h ${minutes % 60} min';
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
