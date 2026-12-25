import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/money/money.dart';
import '../../../core/money/money_input.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/dialog_header.dart';
import '../../categories/domain/entities/category.dart';
import '../domain/commands/create_tariff_command.dart';
import '../domain/entities/tariff.dart';
import 'tariff_labels.dart';

final _hhmm = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// Validated tariff form: category, type, amount > 0 and, for nightly
/// tariffs, an HH:MM window.
class CreateTariffDialog extends StatefulWidget {
  const CreateTariffDialog({
    super.key,
    required this.categories,
    this.tariffs = const [],
    required this.onCreate,
  });

  final List<Category> categories;

  /// The existing ones, to warn when the new price would not be used.
  final List<Tariff> tariffs;
  final void Function(CreateTariffCommand command) onCreate;

  @override
  State<CreateTariffDialog> createState() => _CreateTariffDialogState();
}

class _CreateTariffDialogState extends State<CreateTariffDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _startController = TextEditingController();
  final _endController = TextEditingController();
  late int? _categoryId = widget.categories.firstOrNull?.id;
  TariffType _type = TariffType.hourly;

  bool get _nightly => _type == TariffType.nightly;

  @override
  void dispose() {
    _amountController.dispose();
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  /// The tariff that is charged now for the chosen category and type.
  Tariff? get _inUse {
    final same = widget.tariffs.where(
      (tariff) => tariff.categoryId == _categoryId && tariff.type == _type,
    );
    final unused = tariffsNotCharged(same);
    return _type == TariffType.monthly
        ? null
        : same
              .where((tariff) => tariff.active && !unused.contains(tariff.id))
              .firstOrNull;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    widget.onCreate(
      CreateTariffCommand(
        categoryId: _categoryId!,
        type: _type,
        amount: Money.parse(_amountController.text) ?? 0,
        startTime: _nightly ? _startController.text.trim() : null,
        endTime: _nightly ? _endController.text.trim() : null,
      ),
    );
    Navigator.of(context).pop();
  }

  String? _amount(String? value) {
    final amount = Money.parse(value);
    return amount == null || amount <= 0 ? context.l10n.invalidAmount : null;
  }

  String? _time(String? value) =>
      _hhmm.hasMatch((value ?? '').trim()) ? null : context.l10n.invalidTime;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: DialogHeader(icon: Icons.payments_outlined, title: l10n.tariffNew),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _categoryField(l10n),
              const SizedBox(height: Space.md),
              _typeField(l10n),
              const SizedBox(height: Space.md),
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: moneyInputFormatters(),
                decoration: InputDecoration(labelText: l10n.fieldAmount),
                validator: _amount,
              ),
              if (_nightly) ..._windowFields(l10n),
              if (_inUse case final inUse?) ...[
                const SizedBox(height: Space.md),
                Text(
                  l10n.tariffDuplicate(Money.format(inUse.amount)),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.actionCreate)),
      ],
    );
  }

  List<Widget> _windowFields(AppLocalizations l10n) => [
    const SizedBox(height: Space.md),
    TextFormField(
      controller: _startController,
      keyboardType: TextInputType.datetime,
      decoration: InputDecoration(labelText: l10n.tariffStart),
      validator: _time,
    ),
    const SizedBox(height: Space.md),
    TextFormField(
      controller: _endController,
      keyboardType: TextInputType.datetime,
      decoration: InputDecoration(labelText: l10n.tariffEnd),
      validator: _time,
    ),
  ];

  Widget _categoryField(AppLocalizations l10n) => DropdownButtonFormField<int>(
    isExpanded: true,
    initialValue: _categoryId,
    items: [
      for (final category in widget.categories)
        if (category.id != null)
          DropdownMenuItem(value: category.id, child: Text(category.name)),
    ],
    onChanged: (value) => setState(() => _categoryId = value),
    decoration: InputDecoration(labelText: l10n.fieldCategory),
    validator: (value) => value == null ? l10n.fieldRequired : null,
  );

  Widget _typeField(AppLocalizations l10n) =>
      DropdownButtonFormField<TariffType>(
        isExpanded: true,
        initialValue: _type,
        items: [
          for (final type in TariffType.values)
            DropdownMenuItem(value: type, child: Text(type.label(l10n))),
        ],
        onChanged: (value) => setState(() => _type = value ?? _type),
        decoration: InputDecoration(labelText: l10n.fieldType),
      );
}
