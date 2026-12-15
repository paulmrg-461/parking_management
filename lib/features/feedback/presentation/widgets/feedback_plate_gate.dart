import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/plate_input_field.dart';

class FeedbackPlateGate extends StatelessWidget {
  const FeedbackPlateGate({
    super.key,
    required this.controller,
    required this.onUnlock,
    this.error,
  });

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
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: Layout.minTouch + Space.md,
                      height: Layout.minTouch + Space.md,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.reviews_outlined,
                        size: Space.xl,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Text(
                    l10n.feedbackGateTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    l10n.feedbackGateHint,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: Space.lg),
                  PlateInputField(
                    key: const Key('feedback_plate'),
                    controller: controller,
                    autofocus: true,
                    onSubmitted: (_) => onUnlock(),
                  ),
                  if (error != null)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(top: Space.xs),
                        child: Text(
                          error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: Space.md),
                  FilledButton.icon(
                    onPressed: onUnlock,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(Layout.minTouch),
                    ),
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(l10n.feedbackUnlock),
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
