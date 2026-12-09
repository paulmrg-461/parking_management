import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';

/// Access key prompt for receipts without a token: the plate printed on the
/// receipt unlocks the session. An empty or unknown plate explains itself
/// on the field instead of doing nothing.
class EvidencePlateGate extends StatelessWidget {
  const EvidencePlateGate({
    super.key,
    required this.sessionInvalid,
    required this.controller,
    required this.onUnlock,
    this.error,
  });

  final bool sessionInvalid;
  final TextEditingController controller;
  final VoidCallback onUnlock;

  /// Message under the plate field (null when there is nothing to fix).
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
                  _GateBadge(color: scheme.primaryContainer),
                  const SizedBox(height: Space.md),
                  Text(
                    l10n.evidenceGateTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    l10n.evidenceGateHint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Space.lg),
                  if (sessionInvalid)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l10n.evidenceInvalid,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.error),
                      ),
                    )
                  else
                    _PlateForm(
                      controller: controller,
                      onUnlock: onUnlock,
                      error: error,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GateBadge extends StatelessWidget {
  const _GateBadge({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        width: Layout.minTouch + Space.md,
        height: Layout.minTouch + Space.md,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(
          Icons.lock_outline,
          size: Space.xl,
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

class _PlateForm extends StatelessWidget {
  const _PlateForm({
    required this.controller,
    required this.onUnlock,
    required this.error,
  });

  final TextEditingController controller;
  final VoidCallback onUnlock;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('evidence_plate'),
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => onUnlock(),
          decoration: InputDecoration(
            labelText: l10n.plateLabel,
            prefixIcon: const Icon(Icons.badge_outlined),
            errorText: error,
          ),
        ),
        const SizedBox(height: Space.md),
        FilledButton.icon(
          key: const Key('evidence_unlock'),
          onPressed: onUnlock,
          icon: const Icon(Icons.lock_open),
          label: Text(l10n.evidenceUnlock),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(Layout.minTouch),
          ),
        ),
      ],
    );
  }
}
