import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/dialog_header.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/money/money.dart';
import '../../../core/money/money_input.dart';
import '../../../core/receipt/payment_method.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../invoicing/presentation/widgets/fiscal_customer_form.dart';
import '../../loyalty/presentation/desk_loyalty_section.dart';
import '../../merchants/presentation/desk_merchant_section.dart';
import '../../plate_scanning/domain/ports/plate_image_capture.dart';
import '../domain/entities/check_out_preview.dart';
import 'widgets/cash_payment_box.dart';
import 'widgets/exit_photos_section.dart';
import 'widgets/fare_breakdown_view.dart';
import 'widgets/online_paid_box.dart';
import 'widgets/payment_method_picker.dart';

class CheckoutChoice {
  const CheckoutChoice({
    required this.method,
    this.discountAmount = 0,
    this.discountReason,
    this.lostTicket = false,
    this.lostTicketReason,
    this.cardType,
    this.cashReceived,
    this.fiscalCustomer,
    this.exitPhotos = const [],
  });

  final PaymentMethod method;
  final int discountAmount;
  final String? discountReason;
  final bool lostTicket;
  final String? lostTicketReason;

  /// Card type when the customer pays with card.
  final CardType? cardType;

  /// Cash handed over (null = exact/unknown); only used to show the change.
  final int? cashReceived;

  /// Optional buyer data for the electronic invoice (null = POS document).
  final FiscalCustomer? fiscalCustomer;

  /// Optional exit photos for the damage comparison.
  final List<XFile> exitPhotos;
}

/// Phones get a modal bottom sheet with a sticky charge button; wider screens
/// keep the centered dialog so keyboard and pointer workflows stay unchanged.
const checkoutSheetBreakpoint = 600.0;

/// Asks how the customer paid (and, for admins, an optional audited
/// discount) before closing a session.
Future<CheckoutChoice?> showCheckoutDialog(
  BuildContext context, {
  required String plate,
  required bool canDiscount,
  CheckOutPreview? preview,
  PaymentMethod initialMethod = PaymentMethod.cash,
  MerchantDeskOptions? merchants,
  LoyaltyDeskOptions? loyalty,
  FiscalConfig? fiscal,
  bool online = true,
  bool exitPhotosEnabled = false,
  PlateImageCapture? capture,
}) {
  final asSheet = MediaQuery.sizeOf(context).width < checkoutSheetBreakpoint;
  final dialog = _CheckoutDialog(
    plate: plate,
    canDiscount: canDiscount,
    preview: preview,
    initialMethod: initialMethod,
    merchants: merchants,
    loyalty: loyalty,
    fiscal: fiscal,
    online: online,
    exitPhotosEnabled: exitPhotosEnabled,
    capture: capture,
    asSheet: asSheet,
  );
  if (asSheet) {
    return showModalBottomSheet<CheckoutChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => dialog,
    );
  }
  return showDialog<CheckoutChoice>(context: context, builder: (_) => dialog);
}

class _CheckoutDialog extends StatefulWidget {
  const _CheckoutDialog({
    required this.plate,
    required this.canDiscount,
    this.preview,
    this.initialMethod = PaymentMethod.cash,
    this.merchants,
    this.loyalty,
    this.fiscal,
    this.online = true,
    this.exitPhotosEnabled = false,
    this.capture,
    this.asSheet = false,
  });

  final String plate;
  final bool canDiscount;
  final CheckOutPreview? preview;
  final PaymentMethod initialMethod;
  final MerchantDeskOptions? merchants;
  final LoyaltyDeskOptions? loyalty;
  final FiscalConfig? fiscal;
  final bool online;
  final bool exitPhotosEnabled;
  final PlateImageCapture? capture;
  final bool asSheet;

  @override
  State<_CheckoutDialog> createState() => _CheckoutDialogState();
}

/// Inputs that can carry an inline validation message.
enum _Field { cash, discountAmount, discountReason, lostReason, fiscal }

class _CheckoutDialogState extends State<_CheckoutDialog> {
  /// How many bill shortcuts to offer above the cash field.
  static const _cashShortcuts = 3;

  late PaymentMethod _selected = widget.initialMethod;
  late CheckOutPreview? _preview = widget.preview;
  CardType _cardType = CardType.debit;
  final _cashController = TextEditingController();
  final _discountController = TextEditingController();
  final _reasonController = TextEditingController();
  final _lostReasonController = TextEditingController();
  bool _lostTicket = false;
  final Map<_Field, String> _errors = {};
  final _fiscalKey = GlobalKey<FiscalCustomerFormState>();
  final List<({XFile file, Uint8List bytes})> _exitPhotos = [];
  bool _capturing = false;

  @override
  void dispose() {
    _cashController.dispose();
    _discountController.dispose();
    _reasonController.dispose();
    _lostReasonController.dispose();
    super.dispose();
  }

  int get _discount => widget.canDiscount
      ? Money.parse(_discountController.text.trim()) ?? 0
      : 0;

  /// Total still due after the admin discount. A lost ticket charges the
  /// server's `lost_ticket_amount` (older servers: the regular fare).
  int? get _due {
    final preview = _preview;
    // A lost ticket ignores the online payment (there is no ticket to prove
    // the stay), so its fee is charged in full at the desk.
    final amount = _lostTicket
        ? preview?.lostTicketAmount ?? preview?.amount
        : preview?.deskDue ?? preview?.amount;
    if (amount == null) {
      return null;
    }
    return (amount - _discount).clamp(0, amount);
  }

  /// The customer paid online for this session.
  bool get _paidOnline => (_preview?.onlinePaidAmount ?? 0) > 0;

  /// Paid in full inside the exit window: nothing to collect, no payment
  /// choice to make (the server stores it as `online`).
  bool get _nothingDue => _paidOnline && !_lostTicket && (_due ?? 1) == 0;

  /// A lost ticket is always charged: a monthly pass cannot cover it
  /// (`LostTicketPassMethodError`), so the method falls back to cash.
  void _setLostTicket(bool? value) {
    _lostTicket = value ?? false;
    if (_lostTicket && _selected == PaymentMethod.monthlyPass) {
      _selected = PaymentMethod.cash;
    }
  }

  int? get _cashReceived {
    final value = Money.parse(_cashController.text.trim());
    return value == null || value <= 0 ? null : value;
  }

  /// The smallest bills that cover [due], for one-tap "paid with" input.
  List<int> _billsCovering(int due) => [
    for (final bill in Money.currency.denominations.reversed)
      if (bill > due) bill,
  ].take(_cashShortcuts).toList();

  void _setCash(int amount) {
    _cashController.text = Money.input(amount);
    setState(() => _errors.remove(_Field.cash));
  }

  void _clearError(_Field field) => setState(() => _errors.remove(field));

  /// Validates every input and returns the message per offending field.
  Map<_Field, String> _validate() {
    final l10n = context.l10n;
    final received = _cashReceived;
    final due = _due;
    return {
      if (_discount < 0) _Field.discountAmount: l10n.invalidAmount,
      if (_discount > 0 && _reasonController.text.trim().isEmpty)
        _Field.discountReason: l10n.discountReasonRequired,
      if (_lostTicket && _lostReasonController.text.trim().isEmpty)
        _Field.lostReason: l10n.lostTicketReasonRequired,
      if (_selected == PaymentMethod.cash &&
          !_nothingDue &&
          received != null &&
          due != null &&
          received < due)
        _Field.cash: l10n.checkoutCashShortError,
    };
  }

  Future<void> _addExitPhoto() async {
    final capture = widget.capture;
    if (capture == null || _capturing) return;
    setState(() => _capturing = true);
    try {
      final image = await capture.capture();
      if (image == null) {
        return;
      }
      final bytes = await image.readAsBytes();
      if (mounted) {
        setState(() => _exitPhotos.add((file: image, bytes: bytes)));
      }
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  void _confirm() {
    if (!(_fiscalKey.currentState?.isValid ?? true)) {
      setState(
        () => _errors[_Field.fiscal] = context.l10n.fiscalInvalidCustomer,
      );
      return;
    }
    final errors = _validate();
    if (errors.isNotEmpty) {
      setState(
        () => _errors
          ..clear()
          ..addAll(errors),
      );
      return;
    }
    Navigator.of(context).pop(_choice());
  }

  CheckoutChoice _choice() {
    final discount = _discount;
    return CheckoutChoice(
      method: _selected,
      discountAmount: discount,
      discountReason: discount > 0 ? _reasonController.text.trim() : null,
      lostTicket: _lostTicket,
      lostTicketReason: _lostTicket ? _lostReasonController.text.trim() : null,
      cardType: _selected == PaymentMethod.card ? _cardType : null,
      cashReceived: _selected == PaymentMethod.cash ? _cashReceived : null,
      fiscalCustomer: _fiscalKey.currentState?.customer,
      exitPhotos: [for (final photo in _exitPhotos) photo.file],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.asSheet) {
      return _sheet(context);
    }
    return AlertDialog(
      title: _header(context),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _fields(context),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.actionCancel),
        ),
        _confirmButton(context),
      ],
    );
  }

  Widget _header(BuildContext context) => DialogHeader(
    icon: Icons.payments_outlined,
    title: context.l10n.checkOutSettlement,
  );

  Widget _sheet(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm,
                Space.sm,
                Space.sm,
              ),
              child: Row(
                children: [
                  Expanded(child: _header(context)),
                  IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.md),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: _fields(context),
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                border: Border(
                  top: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.55),
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: scheme.shadow.withValues(alpha: 0.06),
                    blurRadius: 14,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Space.md,
                    Space.sm,
                    Space.md,
                    Space.md,
                  ),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(context.l10n.actionCancel),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(child: _confirmButton(context)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _confirmButton(BuildContext context) {
    final l10n = context.l10n;
    final due = _due;
    return FilledButton.icon(
      key: const Key('checkout_confirm'),
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, Layout.primaryAction),
      ),
      onPressed: _confirm,
      icon: const Icon(Icons.check),
      label: Text(
        _nothingDue
            ? l10n.checkOutConfirmExit
            : due == null
            ? l10n.actionConfirm
            : l10n.checkoutChargeAmount(Money.format(due)),
      ),
    );
  }

  List<Widget> _fields(BuildContext context) {
    final l10n = context.l10n;
    final due = _due;
    return [
      Text(
        l10n.checkOutConfirm(widget.plate),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      if (!widget.online) _buildOfflineHint(context),
      const SizedBox(height: Space.sm),
      if (_preview case final preview?)
        FareBreakdownView(preview: preview)
      else
        Text(
          l10n.slotEstimateUnavailable,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      if (_paidOnline)
        OnlinePaidBox(
          preview: _preview!,
          due: _due ?? 0,
          nothingDue: _nothingDue,
        ),
      if (due != null && _discount > 0) _buildDueRow(context, due),
      if (widget.loyalty case final loyalty?
          when !_lostTicket && !(_preview?.hasPass ?? false))
        DeskLoyaltySection(
          options: loyalty,
          preview: _preview,
          onChanged: (preview) => setState(() => _preview = preview),
        ),
      if (widget.fiscal case final fiscal?
          when widget.online && fiscal.enabled)
        FiscalCustomerForm(key: _fiscalKey, config: fiscal),
      if (_errors[_Field.fiscal] case final error?)
        Padding(
          padding: const EdgeInsets.only(top: Space.xs),
          child: Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (widget.capture != null || !widget.exitPhotosEnabled)
        ExitPhotosSection(
          enabled: widget.exitPhotosEnabled,
          photos: [for (final photo in _exitPhotos) photo.bytes],
          capturing: _capturing,
          onAdd: _addExitPhoto,
          onRemove: (index) => setState(() => _exitPhotos.removeAt(index)),
        ),
      if (widget.merchants case final merchants?
          when !_lostTicket &&
              !(_preview?.hasPass ?? false) &&
              merchants.options.isNotEmpty) ...[
        const SizedBox(height: Space.sm),
        DeskMerchantSection(
          merchants: merchants,
          preview: _preview,
          canRevoke: widget.canDiscount,
          onChanged: (preview) => setState(() => _preview = preview),
        ),
      ],
      const SizedBox(height: Space.sm),
      if (!_nothingDue) ...[
        PaymentMethodPicker(
          selected: _selected,
          lostTicket: _lostTicket,
          cardType: _cardType,
          onMethod: (method) => setState(() {
            _selected = method;
            _errors.remove(_Field.cash);
          }),
          onCardType: (kind) => setState(() => _cardType = kind),
        ),
        if (_selected == PaymentMethod.cash && due != null) ...[
          const SizedBox(height: Space.sm),
          _buildCashBox(due),
        ],
      ],
      const SizedBox(height: Space.sm),
      CheckboxListTile(
        value: _lostTicket,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        onChanged: (value) => setState(() {
          _setLostTicket(value);
          _errors.remove(_Field.lostReason);
        }),
        title: Text(l10n.lostTicket),
        subtitle: Text(l10n.lostTicketHint),
      ),
      if (_lostTicket)
        TextFormField(
          controller: _lostReasonController,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l10n.lostTicketReason,
            errorText: _errors[_Field.lostReason],
          ),
          onChanged: (_) => _clearError(_Field.lostReason),
        ),
      if (widget.canDiscount) ..._buildDiscountFields(context),
    ];
  }

  /// Offline: the charge is queued, so say it before the operator confirms.
  Widget _buildOfflineHint(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Padding(
      key: const Key('checkout_offline_hint'),
      padding: const EdgeInsets.only(top: Space.sm),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: color),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Text(
              context.l10n.checkOutOfflineHint,
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }

  /// The discounted total, so the operator charges what is really owed.
  Widget _buildDueRow(BuildContext context, int due) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Row(
        key: const Key('checkout_due_after_discount'),
        children: [
          Expanded(
            child: Text(
              context.l10n.fareTotal,
              style: theme.textTheme.titleSmall,
            ),
          ),
          Text(
            Money.format(due),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCashBox(int due) => CashPaymentBox(
    due: due,
    bills: _billsCovering(due),
    controller: _cashController,
    received: _cashReceived,
    errorText: _errors[_Field.cash],
    onAmount: _setCash,
    onChanged: () => setState(() => _errors.remove(_Field.cash)),
    onSubmitted: _confirm,
  );

  List<Widget> _buildDiscountFields(BuildContext context) {
    final l10n = context.l10n;
    return [
      const SizedBox(height: Space.sm),
      TextFormField(
        key: const Key('checkout_discount_amount'),
        controller: _discountController,
        keyboardType: TextInputType.number,
        inputFormatters: moneyInputFormatters(),
        decoration: InputDecoration(
          labelText: l10n.discountAmount,
          errorText: _errors[_Field.discountAmount],
        ),
        // The total due and the change follow the discount as it is typed.
        onChanged: (_) => setState(() {
          _errors
            ..remove(_Field.discountAmount)
            ..remove(_Field.cash);
        }),
      ),
      const SizedBox(height: Space.sm),
      TextFormField(
        key: const Key('checkout_discount_reason'),
        controller: _reasonController,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: l10n.discountReason,
          errorText: _errors[_Field.discountReason],
        ),
        onChanged: (_) => _clearError(_Field.discountReason),
      ),
    ];
  }
}
