import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/money/money.dart';
import '../../../../core/money/money_input.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/formatters.dart';
import 'cash_count_sheet.dart';

/// Counted cash (and an optional note) returned by the close/adjust dialogs.
class CloseResult {
  const CloseResult(this.counted, this.notes);

  final int counted;
  final String? notes;
}

class MovementResult {
  const MovementResult(this.amount, this.reason);

  final int amount;
  final String reason;
}

/// Counted-cash input shared by the close and adjust dialogs: currency prefix,
/// helper text, denomination calculator and keyboard `next` flow.
class CountedCashField extends StatelessWidget {
  const CountedCashField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;

  Future<void> _countWithDenominations(BuildContext context) async {
    final total = await showCashCountSheet(context);
    if (total == null || !context.mounted) {
      return;
    }
    controller.text = Money.input(total);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextFormField(
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.next,
      inputFormatters: moneyInputFormatters(),
      decoration: InputDecoration(
        labelText: l10n.shiftCountedCash,
        helperText: l10n.shiftCountHint,
        helperMaxLines: 3,
        prefixText: '${Money.currency.symbol} ',
        suffixIcon: IconButton(
          tooltip: l10n.cashCountTitle,
          icon: const Icon(Icons.calculate_outlined),
          onPressed: () => _countWithDenominations(context),
        ),
      ),
      onChanged: (_) => onChanged(),
      validator: (value) {
        final amount = Money.parse(value);
        return amount == null || amount < 0 ? l10n.invalidAmount : null;
      },
    );
  }
}

String? _requiredText(String? value, String message) =>
    (value ?? '').trim().isEmpty ? message : null;

class AdjustShiftDialog extends StatefulWidget {
  const AdjustShiftDialog({super.key, required this.expected});

  /// Cash the shift should hold, to show the difference while counting.
  final int expected;

  @override
  State<AdjustShiftDialog> createState() => _AdjustShiftDialogState();
}

class _AdjustShiftDialogState extends State<AdjustShiftDialog> {
  final _formKey = GlobalKey<FormState>();
  final _counted = TextEditingController();
  final _reason = TextEditingController();

  @override
  void dispose() {
    _counted.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    Navigator.of(context).pop(
      CloseResult(Money.parse(_counted.text.trim()) ?? 0, _reason.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      // Scrolls above the keyboard on short phones.
      scrollable: true,
      title: Text(l10n.shiftAdjust),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExpectedRow(expected: widget.expected),
            const SizedBox(height: Space.sm),
            CountedCashField(
              controller: _counted,
              onChanged: () => setState(() {}),
            ),
            DifferenceRow(counted: _counted.text, expected: widget.expected),
            const SizedBox(height: Space.md),
            TextFormField(
              controller: _reason,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.shiftReason),
              validator: (value) => _requiredText(value, l10n.fieldRequired),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.actionSave)),
      ],
    );
  }
}

class ExpectedRow extends StatelessWidget {
  const ExpectedRow({super.key, required this.expected});

  final int expected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            context.l10n.shiftExpectedCash,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        Text(
          Formatters.money(expected),
          style: theme.textTheme.titleSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// Live difference while the operator types the counted cash. The sign is also
/// spelled out (surplus / shortfall) so it never relies on color alone.
class DifferenceRow extends StatelessWidget {
  const DifferenceRow({
    super.key,
    required this.counted,
    required this.expected,
  });

  final String counted;
  final int expected;

  @override
  Widget build(BuildContext context) {
    final value = Money.parse(counted.trim());
    if (value == null) {
      return const SizedBox.shrink();
    }
    final difference = value - expected;
    final status = StatusColors.of(context);
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final label = switch (difference) {
      0 => l10n.shiftDifference,
      > 0 => '${l10n.shiftDifference} · ${l10n.shiftSurplus}',
      _ => '${l10n.shiftDifference} · ${l10n.shiftShortfall}',
    };
    return Padding(
      padding: const EdgeInsets.only(top: Space.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          Text(
            Formatters.money(difference),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: difference == 0 ? status.success : theme.colorScheme.error,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class CashMovementDialog extends StatefulWidget {
  const CashMovementDialog({
    super.key,
    required this.type,
    required this.expected,
  });

  final String type;

  /// Cash the drawer should hold now: a withdrawal cannot exceed it and the
  /// dialog previews what is left after the movement.
  final int expected;

  @override
  State<CashMovementDialog> createState() => _CashMovementDialogState();
}

class _CashMovementDialogState extends State<CashMovementDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reason = TextEditingController();

  bool get _withdrawal => widget.type == 'withdrawal';

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    Navigator.of(context).pop(
      MovementResult(
        Money.parse(_amount.text.trim()) ?? 0,
        _reason.text.trim(),
      ),
    );
  }

  String? _validateAmount(String? value) {
    final l10n = context.l10n;
    final amount = Money.parse(value);
    if (amount == null || amount <= 0) {
      return l10n.invalidAmount;
    }
    return _withdrawal && amount > widget.expected
        ? l10n.shiftWithdrawExceeds(Formatters.money(widget.expected))
        : null;
  }

  int? get _expectedAfter {
    final amount = Money.parse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      return null;
    }
    return _withdrawal ? widget.expected - amount : widget.expected + amount;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final after = _expectedAfter;
    return AlertDialog(
      // Scrolls above the keyboard on short phones.
      scrollable: true,
      title: Text(_withdrawal ? l10n.shiftWithdraw : l10n.shiftDeposit),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExpectedRow(expected: widget.expected),
            const SizedBox(height: Space.sm),
            TextFormField(
              controller: _amount,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              inputFormatters: moneyInputFormatters(),
              decoration: InputDecoration(
                labelText: l10n.fieldAmount,
                prefixText: '${Money.currency.symbol} ',
              ),
              onChanged: (_) => setState(() {}),
              validator: _validateAmount,
            ),
            if (after != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.xs),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.shiftExpectedAfter(Formatters.money(after)),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            const SizedBox(height: Space.md),
            TextFormField(
              controller: _reason,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(labelText: l10n.shiftReason),
              validator: (value) => _requiredText(value, l10n.fieldRequired),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.actionConfirm)),
      ],
    );
  }
}

class CloseShiftDialog extends StatefulWidget {
  const CloseShiftDialog({super.key, required this.expected});

  /// Cash the shift should hold, to show the difference while counting.
  final int expected;

  @override
  State<CloseShiftDialog> createState() => _CloseShiftDialogState();
}

class _CloseShiftDialogState extends State<CloseShiftDialog> {
  final _formKey = GlobalKey<FormState>();
  final _counted = TextEditingController();
  final _notes = TextEditingController();

  @override
  void dispose() {
    _counted.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    Navigator.of(context).pop(
      CloseResult(
        Money.parse(_counted.text.trim())!,
        _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      // Scrolls above the keyboard on short phones.
      scrollable: true,
      title: Text(l10n.shiftClose),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExpectedRow(expected: widget.expected),
            const SizedBox(height: Space.sm),
            CountedCashField(
              controller: _counted,
              onChanged: () => setState(() {}),
            ),
            DifferenceRow(counted: _counted.text, expected: widget.expected),
            const SizedBox(height: Space.md),
            TextFormField(
              controller: _notes,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: l10n.shiftNotes),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(onPressed: _save, child: Text(l10n.actionConfirm)),
      ],
    );
  }
}
