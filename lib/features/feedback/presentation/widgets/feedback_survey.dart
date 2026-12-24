import '../../../../core/widgets/error_banner.dart';

import 'package:flutter/material.dart';

import '../../../../core/error/failure.dart';
import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../domain/entities/feedback_invite.dart';
import 'feedback_hero.dart';
import 'feedback_star_picker.dart';

class FeedbackSurvey extends StatelessWidget {
  const FeedbackSurvey({
    super.key,
    required this.invite,
    required this.submitting,
    required this.failure,
    required this.rating,
    required this.comment,
    required this.onRate,
    required this.onSubmit,
  });

  final FeedbackInvite invite;
  final bool submitting;
  final Failure? failure;
  final int rating;
  final TextEditingController comment;
  final ValueChanged<int> onRate;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Layout.maxForm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FeedbackHero(invite: invite),
              const SizedBox(height: Space.md),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        l10n.feedbackRateLabel,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      FeedbackStarPicker(
                        rating: rating,
                        onRate: submitting ? null : onRate,
                      ),
                      const SizedBox(height: Space.xs),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          rating == 0
                              ? l10n.feedbackPickRating
                              : _ratingLabel(l10n, rating),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: rating == 0
                                ? scheme.onSurfaceVariant
                                : scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: Space.lg),
                      TextField(
                        key: const Key('feedback_comment'),
                        controller: comment,
                        enabled: !submitting,
                        maxLength: 500,
                        maxLines: 4,
                        minLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          labelText: l10n.feedbackCommentLabel,
                          hintText: l10n.feedbackCommentHint,
                          alignLabelWithHint: true,
                          prefixIcon: const Padding(
                            padding: EdgeInsets.only(bottom: Space.xl),
                            child: Icon(Icons.chat_bubble_outline),
                          ),
                        ),
                      ),
                      if (failure != null) ...[
                        const SizedBox(height: Space.sm),
                        ErrorBanner(message: l10n.publicFailure(failure!)),
                      ],
                      const SizedBox(height: Space.md),
                      FilledButton.icon(
                        key: const Key('feedback-submit'),
                        onPressed: rating == 0 || submitting ? null : onSubmit,
                        icon: submitting
                            ? const SizedBox.square(
                                dimension: Space.md + Space.xs,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.send_outlined),
                        label: Text(l10n.feedbackSubmit),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(
                            Layout.primaryAction,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _ratingLabel(AppLocalizations l10n, int value) => switch (value) {
    1 => l10n.feedbackRating1,
    2 => l10n.feedbackRating2,
    3 => l10n.feedbackRating3,
    4 => l10n.feedbackRating4,
    _ => l10n.feedbackRating5,
  };
}
