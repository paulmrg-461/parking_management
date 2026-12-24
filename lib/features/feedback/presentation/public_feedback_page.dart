import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/plate_gate.dart';
import '../../../core/widgets/skeleton.dart';
import '../application/public_feedback_cubit.dart';
import 'widgets/feedback_outcomes.dart';
import 'widgets/feedback_survey.dart';

/// Public survey opened by the link/QR on the check-out receipt. No login: the
/// link carries an unguessable token; old receipts carry session + plate.
class PublicFeedbackPage extends StatefulWidget {
  const PublicFeedbackPage({super.key, this.sessionId, this.plate, this.token});

  final int? sessionId;
  final String? plate;

  /// Unguessable access token (`?t=`); when present it replaces session+plate.
  final String? token;

  @override
  State<PublicFeedbackPage> createState() => _PublicFeedbackPageState();
}

class _PublicFeedbackPageState extends State<PublicFeedbackPage> {
  final _plate = TextEditingController();
  final _comment = TextEditingController();
  String? _key;
  int _rating = 0;

  bool _plateMissing = false;

  bool get _hasToken => (widget.token ?? '').trim().isNotEmpty;
  bool get _sessionInvalid => !_hasToken && (widget.sessionId ?? 0) <= 0;

  @override
  void initState() {
    super.initState();
    _key = widget.plate;
    if (!_hasToken && (_sessionInvalid || (_key ?? '').trim().isEmpty)) {
      if (_sessionInvalid) {
        unawaited(_load());
      }
      return;
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    _plate.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() => context.read<PublicFeedbackCubit>().load(
    sessionId: widget.sessionId,
    plate: _key,
    token: widget.token,
  );

  void _unlock() {
    final plate = _plate.text.trim().toUpperCase();
    if (plate.isEmpty) {
      setState(() => _plateMissing = true);
      return;
    }
    setState(() {
      _plateMissing = false;
      _key = plate;
    });
    unawaited(_load());
  }

  void _submit() => unawaited(
    context.read<PublicFeedbackCubit>().submit(
      rating: _rating,
      comment: _comment.text,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.feedbackTitle)),
      body: SafeArea(
        child: BlocBuilder<PublicFeedbackCubit, PublicFeedbackState>(
          builder: (context, state) {
            if (!_hasToken && !_sessionInvalid && (_key ?? '').trim().isEmpty) {
              return PlateGate(
                title: l10n.feedbackGateTitle,
                helper: l10n.feedbackGateHint,
                submitLabel: l10n.feedbackUnlock,
                fieldKey: const Key('feedback_plate'),
                controller: _plate,
                onSubmit: (_) => _unlock(),
                icon: Icons.reviews_outlined,
                errorMessage: _plateMissing ? l10n.evidencePlateRequired : null,
              );
            }
            return switch (state) {
              FeedbackLoading() => const SkeletonCardList(itemCount: 3),
              FeedbackInvalidLink() => EmptyState(
                icon: Icons.link_off,
                title: l10n.feedbackInvalidTitle,
                message: l10n.feedbackInvalidBody,
              ),
              FeedbackFailure(:final failure) => ErrorState(
                message: l10n.publicFailure(failure),
                onRetry: () => unawaited(_load()),
              ),
              FeedbackNotRateable(:final invite) => FeedbackNotice(
                icon: Icons.schedule,
                title: l10n.feedbackPendingTitle,
                message: l10n.feedbackPendingBody,
                lotName: invite.lotName,
              ),
              FeedbackAlready(:final rating) => FeedbackThanks(
                title: l10n.feedbackAlreadyTitle,
                message: l10n.feedbackAlreadyBody,
                rating: rating,
              ),
              FeedbackSubmitted(:final rating) => FeedbackThanks(
                title: l10n.feedbackThanksTitle,
                message: l10n.feedbackThanksBody,
                rating: rating,
              ),
              FeedbackReady(:final invite, :final submitting, :final failure) =>
                FeedbackSurvey(
                  invite: invite,
                  submitting: submitting,
                  failure: failure,
                  rating: _rating,
                  comment: _comment,
                  onRate: (value) => setState(() => _rating = value),
                  onSubmit: _submit,
                ),
            };
          },
        ),
      ),
    );
  }
}
