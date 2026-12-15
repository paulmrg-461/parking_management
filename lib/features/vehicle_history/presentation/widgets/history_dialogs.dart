import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';

class HistoryOwnerDialog extends StatefulWidget {
  const HistoryOwnerDialog({
    super.key,
    required this.initialName,
    required this.initialPhone,
  });

  final String initialName;
  final String initialPhone;

  @override
  State<HistoryOwnerDialog> createState() => HistoryOwnerDialogState();
}

class HistoryOwnerDialogState extends State<HistoryOwnerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  late final _phone = TextEditingController(text: widget.initialPhone);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String? _validateName(AppLocalizations l10n, String? value) {
    final name = (value ?? '').trim();
    return name.isEmpty || name.length >= 2 ? null : l10n.errorInvalidOwnerName;
  }

  String? _validatePhone(AppLocalizations l10n, String? value) {
    final digits = (value ?? '').replaceAll(RegExp(r'\D'), '');
    return digits.isEmpty || (digits.length >= 7 && digits.length <= 15)
        ? null
        : l10n.errorInvalidPhone;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.vehicleOwnerTitle),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.vehicleOwnerHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: Space.md),
              TextFormField(
                key: const Key('owner_name'),
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: l10n.vehicleOwnerNameOptional,
                  hintText: l10n.vehicleOwnerNameHint,
                ),
                validator: (value) => _validateName(l10n, value),
              ),
              const SizedBox(height: Space.sm),
              TextFormField(
                key: const Key('owner_phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: l10n.vehiclePhone,
                  hintText: l10n.vehiclePhoneHint,
                ),
                validator: (value) => _validatePhone(l10n, value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context)
                  .pop((name: _name.text.trim(), phone: _phone.text.trim()));
            }
          },
          child: Text(l10n.actionSave),
        ),
      ],
    );
  }
}

class HistoryNotesDialog extends StatefulWidget {
  const HistoryNotesDialog({super.key, required this.initial});

  final String initial;

  @override
  State<HistoryNotesDialog> createState() => HistoryNotesDialogState();
}

class HistoryNotesDialogState extends State<HistoryNotesDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.vehicleNotes),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        decoration: InputDecoration(hintText: context.l10n.vehicleNotesHint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: Text(context.l10n.actionSave),
        ),
      ],
    );
  }
}
