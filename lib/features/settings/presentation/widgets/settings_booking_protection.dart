import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/error_banner.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../../../core/widgets/submission_feedback.dart';
import '../../../../core/widgets/submission_listener.dart';
import '../../../lots/application/lots_cubit.dart';
import '../../../lots/presentation/lot_role_context.dart';
import '../../application/booking_protection_cubit.dart';
import '../../domain/entities/booking_protection.dart';

const bookingProtectionIcon = Icons.shield_outlined;

/// Captcha and hourly ceiling of the public booking page. It saves on its own
/// (online only, its own RPC), apart from the settings form around it. Only
/// admins of the active lot see it.
class SettingsBookingProtection extends StatelessWidget {
  const SettingsBookingProtection({super.key, this.headerKey});

  /// Anchor for the section index of the page.
  final Key? headerKey;

  /// Whether the page should offer this section.
  static bool isAvailable(BuildContext context) =>
      context.read<BookingProtectionCubit?>() != null &&
      context.watchLotAdmin();

  @override
  Widget build(BuildContext context) {
    if (!isAvailable(context)) {
      return const SizedBox.shrink();
    }
    final lotId = context.select<LotsCubit?, int?>((cubit) {
      final state = cubit?.state;
      return state is LotsLoaded ? state.activeId : null;
    });
    // A lot switch rebuilds the body, which loads the new lot.
    return _ProtectionCard(key: ValueKey(lotId), headerKey: headerKey);
  }
}

class _ProtectionCard extends StatefulWidget {
  const _ProtectionCard({super.key, this.headerKey});

  final Key? headerKey;

  @override
  State<_ProtectionCard> createState() => _ProtectionCardState();
}

class _ProtectionCardState extends State<_ProtectionCard>
    with AutomaticKeepAliveClientMixin {
  /// The settings list disposes far children; unsaved edits must survive.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    unawaited(context.read<BookingProtectionCubit>().load());
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Card(
      margin: const EdgeInsets.only(bottom: Space.sm),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.md,
          Space.sm,
          Space.md,
          Space.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionHeader(
              key: widget.headerKey,
              icon: bookingProtectionIcon,
              title: context.l10n.settingsBookingProtection,
            ),
            const SizedBox(height: Space.sm),
            const _ProtectionBody(),
          ],
        ),
      ),
    );
  }
}

class _ProtectionBody extends StatelessWidget {
  const _ProtectionBody();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final retry = context.read<BookingProtectionCubit>().load;
    return SubmissionListener<BookingProtectionCubit, BookingProtectionState>(
      submissionOf: (state) =>
          state is BookingProtectionLoaded ? state.submission : null,
      onSuccess: (context, _) =>
          showInfoSnack(context, l10n.settingsBookingSaved),
      child: BlocBuilder<BookingProtectionCubit, BookingProtectionState>(
        builder: (context, state) => switch (state) {
          BookingProtectionLoading() => const _ProtectionSkeleton(),
          BookingProtectionEmpty() => _ProtectionEmpty(onRetry: retry),
          BookingProtectionFailure(:final failure) => ErrorState.compact(
            message: l10n.failure(failure),
            onRetry: retry,
          ),
          BookingProtectionLoaded() => _ProtectionForm(state: state),
        },
      ),
    );
  }
}

/// Mirrors the form: switch row, field and button.
class _ProtectionSkeleton extends StatelessWidget {
  const _ProtectionSkeleton();

  @override
  Widget build(BuildContext context) => const SkeletonPulse(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SkeletonBox(height: Layout.minTouch),
        SizedBox(height: Space.md),
        SkeletonBox(height: Layout.minTouch),
        SizedBox(height: Space.md),
        SkeletonBox(height: Layout.minTouch),
      ],
    ),
  );
}

class _ProtectionEmpty extends StatelessWidget {
  const _ProtectionEmpty({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    key: const Key('settings_booking_empty'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Note(
        icon: Icons.inbox_outlined,
        text: context.l10n.settingsBookingEmpty,
      ),
      const SizedBox(height: Space.sm),
      TextButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: Text(context.l10n.actionRetry),
      ),
    ],
  );
}

class _ProtectionForm extends StatelessWidget {
  const _ProtectionForm({required this.state});

  final BookingProtectionLoaded state;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _CaptchaSwitch(state: state),
      const SizedBox(height: Space.sm),
      _LimitField(state: state, onSubmitted: () => _save(context)),
      const SizedBox(height: Space.md),
      _SaveButton(state: state, onPressed: () => _save(context)),
    ],
  );

  /// A lot that requires the captcha refuses every booking when the server has
  /// no Turnstile secret: ask first unless the server said it has one.
  Future<void> _save(BuildContext context) async {
    final cubit = context.read<BookingProtectionCubit>();
    if (!state.canSave) {
      return;
    }
    final unsure = state.enablesCaptcha && state.server != CaptchaServer.ready;
    if (unsure && !await _confirmCaptcha(context)) {
      return;
    }
    await cubit.save();
  }

  Future<bool> _confirmCaptcha(BuildContext context) {
    final l10n = context.l10n;
    return ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: l10n.settingsBookingConfirmTitle,
        body: l10n.settingsBookingConfirmBody,
        confirmLabel: l10n.settingsBookingConfirm,
        destructive: true,
      ),
    );
  }
}

class _CaptchaSwitch extends StatelessWidget {
  const _CaptchaSwitch({required this.state});

  final BookingProtectionLoaded state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<BookingProtectionCubit>();
    final configured = cubit.captchaConfigured;
    final missingSecret = state.server == CaptchaServer.missing;
    // Off is always reachable; on needs both keys (or to be on already).
    final allowed =
        (configured && !missingSecret) || state.captcha || state.saved.captcha;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const Key('settings_booking_captcha'),
          contentPadding: EdgeInsets.zero,
          value: state.captcha,
          onChanged: allowed && !state.submission.isInProgress
              ? cubit.editCaptcha
              : null,
          title: Text(l10n.settingsBookingCaptcha),
          subtitle: Text(l10n.settingsBookingCaptchaHint),
        ),
        if (!configured) ...[
          const SizedBox(height: Space.xs),
          if (state.saved.captcha)
            ErrorBanner(message: l10n.settingsBookingCaptchaBlocked)
          else
            _Note(
              key: const Key('settings_booking_missing_key'),
              icon: Icons.info_outline,
              text: l10n.settingsBookingCaptchaMissingKey,
            ),
          const SizedBox(height: Space.sm),
        ],
        if (missingSecret) ...[
          const SizedBox(height: Space.xs),
          if (state.saved.captcha)
            ErrorBanner(message: l10n.settingsBookingSecretBlocked)
          else
            // The answer may arrive after the form, so it is announced.
            Semantics(
              liveRegion: true,
              child: _Note(
                key: const Key('settings_booking_missing_secret'),
                icon: Icons.info_outline,
                text: l10n.settingsBookingSecretMissing,
              ),
            ),
          const SizedBox(height: Space.sm),
        ],
      ],
    );
  }
}

/// Plain `TextField`: a `FormField` here would join the settings form and let
/// this section block its save.
class _LimitField extends StatefulWidget {
  const _LimitField({required this.state, required this.onSubmitted});

  final BookingProtectionLoaded state;
  final VoidCallback onSubmitted;

  @override
  State<_LimitField> createState() => _LimitFieldState();
}

class _LimitFieldState extends State<_LimitField> {
  late final _controller = TextEditingController(text: widget.state.limitInput);

  @override
  void didUpdateWidget(_LimitField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only when the value came from the server, never while typing.
    if (_controller.text != widget.state.limitInput) {
      _controller.text = widget.state.limitInput;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return TextField(
      key: const Key('settings_booking_limit'),
      controller: _controller,
      enabled: !widget.state.submission.isInProgress,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      onChanged: context.read<BookingProtectionCubit>().editLimit,
      onSubmitted: (_) => widget.onSubmitted(),
      decoration: InputDecoration(
        labelText: l10n.settingsBookingLimit,
        helperText: l10n.settingsBookingLimitHint,
        helperMaxLines: 4,
        errorText: widget.state.limit == null
            ? l10n.settingsBookingLimitInvalid
            : null,
        errorMaxLines: 3,
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.state, required this.onPressed});

  final BookingProtectionLoaded state;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    key: const Key('settings_booking_save'),
    onPressed: state.canSave ? onPressed : null,
    icon: state.submission.isInProgress
        ? const SizedBox.square(
            dimension: Layout.navIcon,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.save_outlined),
    label: Text(context.l10n.settingsBookingSave),
  );
}

class _Note extends StatelessWidget {
  const _Note({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: Layout.navIcon, color: color),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
