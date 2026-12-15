import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import 'plate_input_field.dart';

/// Shared access card for public pages that ask for the plate on the receipt
/// before showing evidence or feedback. The error is a live region, empty
/// submissions are validated by the caller (it owns the message) and [busy]
/// swaps the CTA for a spinner.
class PlateGate extends StatefulWidget {
  const PlateGate({
    super.key,
    required this.title,
    required this.helper,
    required this.submitLabel,
    required this.onSubmit,
    this.controller,
    this.fieldKey,
    this.submitKey,
    this.icon = Icons.lock_outline,
    this.errorMessage,
    this.blockedMessage,
    this.busy = false,
  });

  final String title;
  final String helper;
  final String submitLabel;
  final ValueChanged<String> onSubmit;
  final TextEditingController? controller;
  final Key? fieldKey;
  final Key? submitKey;
  final IconData icon;

  /// Message under the plate field (null when there is nothing to fix).
  final String? errorMessage;

  /// Replaces the form with a dead-link explanation (e.g. invalid session id).
  final String? blockedMessage;
  final bool busy;

  @override
  State<PlateGate> createState() => _PlateGateState();
}

class _PlateGateState extends State<PlateGate> {
  late final TextEditingController _controller =
      widget.controller ?? TextEditingController();

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Layout.maxForm),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _GateBadge(icon: widget.icon),
                  const SizedBox(height: Space.md),
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    widget.helper,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Space.lg),
                  if (widget.blockedMessage case final message?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error),
                      ),
                    )
                  else
                    ..._form(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _form(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final error = widget.errorMessage;
    return [
      PlateInputField(
        key: widget.fieldKey,
        controller: _controller,
        autofocus: true,
        onSubmitted: (_) => _submit(),
      ),
      if (error != null)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Text(
              error,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
        ),
      const SizedBox(height: Space.md),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Layout.primaryAction),
        child: FilledButton.icon(
          key: widget.submitKey,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(Layout.primaryAction),
          ),
          onPressed: widget.busy ? null : _submit,
          icon: widget.busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.lock_open),
          label: Text(widget.submitLabel),
        ),
      ),
    ];
  }

  void _submit() {
    widget.onSubmit(_controller.text.trim().toUpperCase());
  }
}

class _GateBadge extends StatelessWidget {
  const _GateBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: Layout.minTouch + Space.md,
        height: Layout.minTouch + Space.md,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.lg),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primaryContainer,
              Color.lerp(
                scheme.primaryContainer,
                scheme.secondaryContainer,
                0.6,
              )!,
            ],
          ),
          border: Border.all(color: scheme.primary.withValues(alpha: 0.14)),
        ),
        child: Icon(icon, size: Space.xl, color: scheme.onPrimaryContainer),
      ),
    );
  }
}
