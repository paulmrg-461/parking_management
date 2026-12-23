import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/region/country.dart';
import '../../../core/region/plate_rules.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton.dart';
import '../application/public_booking_cubit.dart';
import '../domain/entities/public_booking.dart';
import '../domain/phone_rules.dart';
import '../../waitlist/presentation/public_waitlist_card.dart';
import 'captcha/booking_captcha_field.dart';
import 'captcha/captcha_request.dart';
import 'captcha/turnstile_view.dart';
import 'booking_helpers.dart';
import 'widgets/booking_category_card.dart';
import 'widgets/booking_confirmation.dart';
import 'widgets/booking_forecast_card.dart';
import 'widgets/booking_form_card.dart';
import 'widgets/booking_hero.dart';
import 'widgets/booking_lookup_card.dart';
import 'widgets/booking_no_space.dart';
import 'widgets/booking_notice.dart';

/// Public, mobile-first customer page: the site's real availability and a
/// direct reservation, no account needed.
class PublicBookingPage extends StatefulWidget {
  const PublicBookingPage({
    super.key,
    required this.lotId,
    this.refreshInterval = const Duration(minutes: 1),
    this.captchaSiteKey = '',
    this.captchaBuilder,
    this.waitlistCode,
  });

  final int lotId;

  /// Public Turnstile site key (`TURNSTILE_SITE_KEY`). Empty means the
  /// deployment has no captcha and the form books as it always did.
  final String captchaSiteKey;

  /// Captcha widget; defaults to Turnstile where the platform can render it
  /// (the browser). Tests inject a fake.
  final CaptchaBuilder? captchaBuilder;

  /// How often the availability is re-read while the form is open (`null`
  /// disables it, e.g. in tests).
  final Duration? refreshInterval;

  /// Waitlist code from the deep link (`/reserve?lot=1&waitlist=42`).
  final int? waitlistCode;

  @override
  State<PublicBookingPage> createState() => _PublicBookingPageState();
}

class _PublicBookingPageState extends State<PublicBookingPage> {
  final _formKey = GlobalKey<FormState>();
  final _plate = TextEditingController();
  final _phone = TextEditingController();
  final _name = TextEditingController();
  int? _categoryId;
  int _hours = 2;
  String? _categoryError;
  Timer? _refreshTimer;

  /// Proof from the captcha widget; single use, so it is dropped after every
  /// submit and whenever the widget says it expired or failed.
  String? _captchaToken;
  _CaptchaProblem? _captchaProblem;

  /// Bumped to throw the current challenge away and render a fresh one.
  int _captchaEpoch = 0;

  CaptchaBuilder? get _captchaBuilder =>
      widget.captchaBuilder ?? (turnstileSupported ? buildTurnstile : null);

  bool get _captchaOn =>
      widget.captchaSiteKey.isNotEmpty && _captchaBuilder != null;

  @override
  void initState() {
    super.initState();
    unawaited(context.read<PublicBookingCubit>().load(widget.lotId));
    final interval = widget.refreshInterval;
    if (interval != null) {
      _refreshTimer = Timer.periodic(interval, (_) => _refreshAvailability());
    }
  }

  /// A customer may leave the page open while deciding; the numbers should
  /// not go stale, and a silent refresh never replaces the form with a
  /// skeleton (the screen they are reading stays put).
  void _refreshAvailability() {
    if (!mounted) {
      return;
    }
    final cubit = context.read<PublicBookingCubit>();
    final state = cubit.state;
    if (state.status != PublicBookingStatus.loaded ||
        state.submitting ||
        state.cancelling) {
      return;
    }
    unawaited(cubit.refresh());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _plate.dispose();
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _cancel(
    BuildContext context,
    PublicReservation reservation,
  ) async {
    final confirmed = await confirmCancel(context, reservation.plate);
    if (confirmed && context.mounted) {
      await context.read<PublicBookingCubit>().cancel();
    }
  }

  /// Lot country from the availability (Colombia until it loads).
  Country get _country =>
      context.read<PublicBookingCubit>().state.availability?.country ??
      Country.co;

  Future<void> _submit() async {
    final l10n = context.l10n;
    final valid = _formKey.currentState?.validate() ?? false;
    if (_categoryId == null) {
      setState(() => _categoryError = l10n.bookingSelectCategory);
    }
    if (!valid || _categoryId == null) {
      return;
    }
    final token = _captchaToken;
    if (_captchaOn && token == null) {
      setState(() => _captchaProblem ??= _CaptchaProblem.pending);
      return;
    }
    await context.read<PublicBookingCubit>().submit(
      plate: PlateRules.normalize(_plate.text, _country),
      categoryId: _categoryId!,
      hours: _hours,
      phone: normalizeMobilePhone(_phone.text, _country) ?? _phone.text.trim(),
      name: _name.text.trim(),
      captchaToken: _captchaOn ? token : null,
    );
    // The server consumed the token whatever the answer was; the next
    // attempt (or the next booking) needs a new challenge.
    if (mounted && _captchaOn) {
      _restartCaptcha();
    }
  }

  void _restartCaptcha() {
    setState(() {
      _captchaToken = null;
      _captchaProblem = null;
      _captchaEpoch++;
    });
  }

  void _captchaSolved(String token) {
    setState(() {
      _captchaToken = token;
      _captchaProblem = null;
    });
  }

  void _captchaBroke(_CaptchaProblem problem) {
    if (!mounted) {
      return;
    }
    setState(() {
      _captchaToken = null;
      _captchaProblem = problem;
    });
  }

  void _pickCategory(int categoryId) {
    setState(() {
      _categoryId = categoryId;
      _categoryError = null;
    });
    _requestEstimate();
  }

  void _pickHours(int hours) {
    setState(() => _hours = hours);
    _requestEstimate();
  }

  void _requestEstimate() {
    final categoryId = _categoryId;
    if (categoryId == null) {
      return;
    }
    unawaited(
      context.read<PublicBookingCubit>().estimate(
        categoryId: categoryId,
        hours: _hours,
      ),
    );
  }

  /// A full reload drops the estimate; the vehicle stays chosen.
  Future<void> _reload() async {
    await context.read<PublicBookingCubit>().load(widget.lotId);
    if (mounted) {
      _requestEstimate();
    }
  }

  String? _categoryName(PublicBookingAvailability availability) {
    for (final category in availability.categories) {
      if (category.id == _categoryId) {
        return category.name;
      }
    }
    return null;
  }

  /// The queue, rendered only when some category has no space. The card hides
  /// itself when the lot has the waitlist off.
  Widget _waitlist(PublicBookingAvailability availability) =>
      PublicWaitlistCard(
        lotId: widget.lotId,
        fullCategories: [
          for (final category in availability.categories)
            if (category.isFull) (id: category.id, name: category.name),
        ],
        initialCode: widget.waitlistCode,
        captchaSiteKey: widget.captchaSiteKey,
        captchaBuilder: _captchaBuilder,
      );

  Widget? _captchaField(BuildContext context) {
    final builder = _captchaBuilder;
    if (!_captchaOn || builder == null) {
      return null;
    }
    final l10n = context.l10n;
    final problem = _captchaProblem;
    return BookingCaptchaField(
      captcha: KeyedSubtree(
        key: ValueKey(_captchaEpoch),
        child: builder(
          context,
          CaptchaRequest(
            siteKey: widget.captchaSiteKey,
            onToken: _captchaSolved,
            onExpired: () => _captchaBroke(_CaptchaProblem.expired),
            onError: () => _captchaBroke(_CaptchaProblem.failed),
          ),
        ),
      ),
      message: switch (problem) {
        null => null,
        _CaptchaProblem.pending => l10n.bookingCaptchaPending,
        _CaptchaProblem.expired => l10n.bookingCaptchaExpired,
        _CaptchaProblem.failed => l10n.bookingCaptchaFailed,
      },
      canRetry: problem != null && problem != _CaptchaProblem.pending,
      onRetry: _restartCaptcha,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: BlocBuilder<PublicBookingCubit, PublicBookingState>(
          builder: (context, state) => switch (state.status) {
            PublicBookingStatus.initial ||
            PublicBookingStatus.loading => const SkeletonCardList(itemCount: 3),
            PublicBookingStatus.failure => ErrorState(
              message: bookingErrorText(l10n, state.failure),
              onRetry: _reload,
            ),
            PublicBookingStatus.loaded => _loaded(context, state, l10n),
          },
        ),
      ),
    );
  }

  Widget _loaded(
    BuildContext context,
    PublicBookingState state,
    AppLocalizations l10n,
  ) {
    if (state.cancelled) {
      return BookingCancelled(
        onAnother: context.read<PublicBookingCubit>().reset,
      );
    }
    final reservation = state.reservation;
    if (reservation != null) {
      return BookingConfirmation(
        reservation: reservation,
        cancelling: state.cancelling,
        error: state.actionFailure == null
            ? null
            : bookingErrorText(l10n, state.actionFailure),
        onAnother: context.read<PublicBookingCubit>().reset,
        onCancel: () => _cancel(context, reservation),
      );
    }
    final availability = state.availability!;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: ListView(
          padding: const EdgeInsets.all(Space.md),
          children: [
            BookingHero(availability: availability),
            const SizedBox(height: Space.lg),
            SectionHeader(
              icon: Icons.event_available_outlined,
              title: l10n.bookingSectionAvailability,
              subtitle: l10n.bookingSectionHint,
              action: IconButton(
                tooltip: l10n.bookingRefresh,
                icon: const Icon(Icons.refresh),
                onPressed: _reload,
              ),
            ),
            const SizedBox(height: Space.sm),
            if (availability.categories.isEmpty)
              BookingNotice(
                icon: Icons.info_outline,
                message: l10n.bookingEmpty,
              )
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 620;
                  final width = wide
                      ? (constraints.maxWidth - Space.sm) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.sm,
                    children: [
                      for (final category in availability.categories)
                        SizedBox(
                          width: width,
                          child: BookingCategoryCard(
                            category: category,
                            currency: availability.currency,
                            selected: _categoryId == category.id,
                            onSelect: category.isFull
                                ? null
                                : () => _pickCategory(category.id),
                          ),
                        ),
                    ],
                  );
                },
              ),
            if (availability.forecast.isVisible) ...[
              const SizedBox(height: Space.lg),
              BookingForecastCard(forecast: availability.forecast),
            ],
            if (!availability.hasAvailability) ...[
              const SizedBox(height: Space.lg),
              BookingNoSpace(availability: availability),
              _waitlist(availability),
            ] else ...[
              if (availability.categories.any((category) => category.isFull))
                _waitlist(availability),
              const SizedBox(height: Space.lg),
              BookingFormCard(
                formKey: _formKey,
                plate: _plate,
                phone: _phone,
                name: _name,
                hours: _hours,
                country: availability.country,
                categoryName: _categoryName(availability),
                categoryError: _categoryError,
                submitting: state.submitting,
                error: state.actionFailure == null
                    ? null
                    : bookingErrorText(l10n, state.actionFailure),
                captcha: _captchaField(context),
                estimate: state.estimate,
                onHours: _pickHours,
                onSubmit: _submit,
                onPolicies: () => context.push('/policies?lot=${widget.lotId}'),
              ),
            ],
            const SizedBox(height: Space.lg),
            BookingLookupCard(
              country: availability.country,
              loading: state.lookupLoading,
              done: state.lookupDone,
              result: state.lookupResult,
              error: state.lookupFailure == null
                  ? null
                  : bookingErrorText(l10n, state.lookupFailure),
              cancelling: state.cancelling,
              onLookup: (code, phone) => context
                  .read<PublicBookingCubit>()
                  .lookup(code: code, phone: phone),
              onCancel: context.read<PublicBookingCubit>().cancelLookup,
            ),
            const SizedBox(height: Space.lg),
            Text(
              l10n.bookingFooter,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.md),
          ],
        ),
      ),
    );
  }
}

/// Why the captcha block is asking for attention.
enum _CaptchaProblem { pending, expired, failed }
