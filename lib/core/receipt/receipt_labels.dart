import 'pass_receipt_lines.dart';

/// Labels used by the printed receipts (PDF and thermal), which cannot reach
/// the Flutter localization delegates. The on-screen receipt already renders
/// `context.l10n`; the paper one follows the same app language.
class ReceiptLabels {
  const ReceiptLabels({
    required this.checkInTitle,
    required this.checkOutTitle,
    required this.plate,
    required this.entry,
    required this.exit,
    required this.duration,
    required this.photos,
    required this.pendingSync,
    required this.total,
    required this.discount,
    required this.payment,
    required this.received,
    required this.change,
    required this.ticket,
    required this.generatedOn,
    required this.thanks,
    required this.scanHint,
    required this.evidenceHint,
    required this.feedbackHint,
    required this.paymentMethod,
    required this.onlinePaid,
    required this.gross,
    required this.benefit,
    required this.pricingRule,
    required this.loyaltyVisit,
    required this.loyaltyReward,
    required this.loyaltyRewardEarned,
    required this.fiscalInvoice,
    required this.fiscalPos,
    required this.cufeLabel,
    required this.fiscalPendingLabel,
    required this.pass,
  });

  final String checkInTitle;
  final String checkOutTitle;
  final String plate;
  final String entry;
  final String exit;
  final String duration;
  final String photos;
  final String pendingSync;
  final String total;
  final String discount;
  final String payment;
  final String received;
  final String change;
  final String ticket;
  final String generatedOn;
  final String thanks;

  /// Caption under the QR that opens the check-out flow.
  final String scanHint;

  /// Caption under the smaller QR that opens the public evidence page.
  final String evidenceHint;

  /// Caption under the QR that opens the customer survey.
  final String feedbackHint;

  /// "Paid online" row on a settled check-out that had a partial payment.
  final String onlinePaid;

  /// Fare before the automatic lines (`Tarifa` / `Fare`).
  final String gross;

  /// Prefix of one automatic line (`Convenio` / `Agreement`).
  final String benefit;

  /// Prefix of the locked dynamic-pricing rate (`Tarifa` / `Rate`).
  final String pricingRule;

  /// "Visita n de N" on the paper receipt.
  final String Function(int current, int total) loyaltyVisit;

  /// The reward adjustment line (`Recompensa` / `Reward`).
  final String loyaltyReward;

  /// The visit that earned a reward.
  final String loyaltyRewardEarned;

  /// Fiscal document titles (ASCII only for thermal printers).
  final String fiscalInvoice;
  final String fiscalPos;
  final String cufeLabel;
  final String fiscalPendingLabel;

  /// Receipt of a monthly pass payment.
  final PassReceiptLabels pass;

  /// Localizes a wire value (`cash`, `card`, `transfer`, `monthly_pass`,
  /// `exempt`, `online`) plus the optional card type (`debit`/`credit`).
  final String Function(String method, String? cardType) paymentMethod;

  /// Accent-free labels: thermal printers run on a CP437 code page.
  static const spanish = ReceiptLabels(
    checkInTitle: 'RECIBO DE ENTRADA',
    checkOutTitle: 'RECIBO DE SALIDA',
    plate: 'Placa',
    entry: 'Entrada',
    exit: 'Salida',
    duration: 'Tiempo',
    photos: 'Fotos',
    pendingSync: 'PENDIENTE DE SINCRONIZAR',
    total: 'Total',
    discount: 'Descuento',
    payment: 'Pago',
    received: 'Recibido',
    change: 'Cambio',
    ticket: 'Ticket',
    generatedOn: 'Generado el',
    thanks: 'Gracias por su visita',
    scanHint: 'Presente este codigo al salir',
    evidenceHint: 'Evidencias del vehiculo (clave: placa)',
    feedbackHint: 'Califica tu visita',
    onlinePaid: 'Pagado en linea',
    gross: 'Tarifa',
    benefit: 'Convenio',
    pricingRule: 'Tarifa',
    loyaltyVisit: _loyaltyVisitEs,
    loyaltyReward: 'Recompensa',
    loyaltyRewardEarned: 'Recompensa ganada',
    fiscalInvoice: 'FACTURA ELECTRONICA DE VENTA',
    fiscalPos: 'DOCUMENTO EQUIVALENTE POS',
    cufeLabel: 'CUFE',
    fiscalPendingLabel: 'Documento electronico en proceso',
    pass: PassReceiptLabels(
      title: 'RECIBO DE MENSUALIDAD',
      plate: 'Placa',
      holder: 'Titular',
      period: 'Periodo',
      charge: 'Fecha del cobro',
      paidAt: 'Fecha de pago',
      method: 'Pago',
      number: 'Pago No.',
      registeredBy: 'Registrado por',
      voided: 'PAGO ANULADO: este recibo no prueba un pago',
      paymentMethod: _passPaymentEs,
    ),
    paymentMethod: _paymentEs,
  );

  static const english = ReceiptLabels(
    checkInTitle: 'CHECK-IN RECEIPT',
    checkOutTitle: 'CHECK-OUT RECEIPT',
    plate: 'Plate',
    entry: 'Entry',
    exit: 'Exit',
    duration: 'Duration',
    photos: 'Photos',
    pendingSync: 'PENDING SYNC',
    total: 'Total',
    discount: 'Discount',
    payment: 'Payment',
    received: 'Received',
    change: 'Change',
    ticket: 'Ticket',
    generatedOn: 'Generated on',
    thanks: 'Thank you for your visit',
    scanHint: 'Show this code at the exit',
    evidenceHint: 'Vehicle evidence (key: plate)',
    feedbackHint: 'Rate your visit',
    onlinePaid: 'Paid online',
    gross: 'Fare',
    benefit: 'Agreement',
    pricingRule: 'Rate',
    loyaltyVisit: _loyaltyVisitEn,
    loyaltyReward: 'Reward',
    loyaltyRewardEarned: 'Reward earned',
    fiscalInvoice: 'ELECTRONIC SALES INVOICE',
    fiscalPos: 'POS EQUIVALENT DOCUMENT',
    cufeLabel: 'CUFE',
    fiscalPendingLabel: 'Electronic document in process',
    pass: PassReceiptLabels(
      title: 'MONTHLY PASS RECEIPT',
      plate: 'Plate',
      holder: 'Holder',
      period: 'Period',
      charge: 'Charge date',
      paidAt: 'Paid on',
      method: 'Payment',
      number: 'Payment No.',
      registeredBy: 'Registered by',
      voided: 'PAYMENT VOIDED: this receipt proves no payment',
      paymentMethod: _passPaymentEn,
    ),
    paymentMethod: _paymentEn,
  );

  /// Falls back to Spanish for any other locale.
  factory ReceiptLabels.forLanguage(String languageCode) =>
      languageCode == 'en' ? english : spanish;

  static String _passPaymentEs(String method) => _paymentEs(method, null);

  static String _passPaymentEn(String method) => _paymentEn(method, null);

  static String _paymentEs(String method, String? cardType) => switch (method) {
    'card' when cardType == 'debit' => 'Tarjeta debito',
    'card' when cardType == 'credit' => 'Tarjeta credito',
    'cash' => 'Efectivo',
    'card' => 'Tarjeta',
    'transfer' => 'Transferencia',
    'monthly_pass' => 'Mensualidad',
    'exempt' => 'Exento',
    'online' => 'En linea',
    _ => method,
  };

  static String _paymentEn(String method, String? cardType) => switch (method) {
    'card' when cardType == 'debit' => 'Debit card',
    'card' when cardType == 'credit' => 'Credit card',
    'cash' => 'Cash',
    'card' => 'Card',
    'transfer' => 'Transfer',
    'monthly_pass' => 'Monthly pass',
    'exempt' => 'Exempt',
    'online' => 'Online',
    _ => method,
  };
}

String _loyaltyVisitEs(int current, int total) => 'Visita $current de $total';

String _loyaltyVisitEn(int current, int total) => 'Visit $current of $total';
