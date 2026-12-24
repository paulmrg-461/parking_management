import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/booking_protection.dart';
import '../domain/repositories/booking_protection_repository.dart';

sealed class BookingProtectionState extends Equatable {
  const BookingProtectionState();

  @override
  List<Object?> get props => const [];
}

final class BookingProtectionLoading extends BookingProtectionState {
  const BookingProtectionLoading();
}

/// The lot has no settings row yet.
final class BookingProtectionEmpty extends BookingProtectionState {
  const BookingProtectionEmpty();
}

final class BookingProtectionFailure extends BookingProtectionState {
  const BookingProtectionFailure(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// The [saved] values plus the edits on top of them.
final class BookingProtectionLoaded extends BookingProtectionState {
  const BookingProtectionLoaded({
    required this.saved,
    required this.captcha,
    required this.limitInput,
    this.submission = const SubmissionIdle(),
    this.server = CaptchaServer.unknown,
  });

  BookingProtectionLoaded.of(
    BookingProtection saved, {
    Submission submission = const SubmissionIdle(),
  }) : this(
         saved: saved,
         captcha: saved.captcha,
         limitInput: '${saved.hourlyLimit}',
         submission: submission,
       );

  final BookingProtection saved;
  final bool captcha;

  /// Text as typed, so an invalid ceiling can be shown and corrected.
  final String limitInput;
  final Submission submission;
  final CaptchaServer server;

  /// Null while the typed ceiling is out of range.
  int? get limit => BookingProtection.parseHourlyLimit(limitInput);
  bool get limitEdited => limit != saved.hourlyLimit;
  bool get captchaEdited => captcha != saved.captcha;
  bool get dirty => limitEdited || captchaEdited;
  bool get enablesCaptcha => captcha && !saved.captcha;
  bool get canSave => dirty && limit != null && !submission.isInProgress;

  BookingProtectionLoaded copyWith({
    bool? captcha,
    String? limitInput,
    CaptchaServer? server,
    Submission submission = const SubmissionIdle(),
  }) => BookingProtectionLoaded(
    saved: saved,
    captcha: captcha ?? this.captcha,
    limitInput: limitInput ?? this.limitInput,
    submission: submission,
    server: server ?? this.server,
  );

  @override
  List<Object?> get props => [saved, captcha, limitInput, submission, server];
}

/// Captcha requirement and hourly ceiling of the public booking page.
class BookingProtectionCubit extends ResilientCubit<BookingProtectionState> {
  BookingProtectionCubit(this._repository, {required this.captchaConfigured})
    : super(const BookingProtectionLoading());

  final BookingProtectionRepository _repository;

  /// Whether this build carries a Turnstile site key. Without it the booking
  /// page cannot render the challenge, so requiring it blocks every booking.
  final bool captchaConfigured;

  /// Drops a read that an edit's save or a newer read made stale.
  int _revision = 0;

  /// Last answer about the server's secret, and the request it came from.
  CaptchaServer _server = CaptchaServer.unknown;
  int _serverRequest = 0;

  /// Edits held while a failed refresh hides the form.
  BookingProtectionLoaded? _held;

  bool get hasUnsavedEdits => _draft != null;

  BookingProtectionLoaded? get _draft {
    final current = state;
    if (current is! BookingProtectionLoaded) {
      return _held;
    }
    return current.dirty ? current : null;
  }

  /// Unsaved edits of the same lot survive a refresh, even a failed one.
  Future<void> load() async {
    unawaited(_askServer());
    final revision = ++_revision;
    _held = _draft;
    if (_held == null || state is! BookingProtectionLoaded) {
      emit(const BookingProtectionLoading());
    }
    try {
      final saved = await _repository.load();
      if (revision == _revision) {
        emit(
          saved == null
              ? const BookingProtectionEmpty()
              : _withServer(_merge(saved)),
        );
      }
    } on Failure catch (failure) {
      if (revision == _revision) {
        emit(BookingProtectionFailure(failure));
      }
    }
  }

  /// Beside the form, never before it: the answer only adds a safeguard.
  Future<void> _askServer() async {
    final request = ++_serverRequest;
    final answer = await _repository.captchaServer();
    if (request != _serverRequest) {
      return;
    }
    _server = answer;
    final current = state;
    if (current is BookingProtectionLoaded) {
      emit(_withServer(current));
    }
  }

  /// [form] with the last known answer. It undoes a switch turned on before
  /// the server said it cannot check a captcha, unless a save already sent it.
  BookingProtectionLoaded _withServer(BookingProtectionLoaded form) =>
      form.copyWith(
        captcha:
            form.submission.isInProgress ||
                _canRequire(form.captcha, form.saved)
            ? null
            : form.saved.captcha,
        server: _server,
        submission: form.submission,
      );

  BookingProtectionLoaded _merge(BookingProtection saved) {
    final fresh = BookingProtectionLoaded.of(saved);
    final draft = _draft;
    if (draft == null || draft.saved.lotId != saved.lotId) {
      return fresh;
    }
    return fresh.copyWith(
      captcha: draft.captchaEdited && _canRequire(draft.captcha, saved)
          ? draft.captcha
          : null,
      limitInput: draft.limitEdited ? draft.limitInput : null,
    );
  }

  /// Turning the captcha off, or leaving it on, is always possible.
  bool _canRequire(bool captcha, BookingProtection saved) =>
      !captcha ||
      saved.captcha ||
      (captchaConfigured && _server != CaptchaServer.missing);

  void editCaptcha(bool value) {
    final current = _editable();
    if (current != null && _canRequire(value, current.saved)) {
      emit(current.copyWith(captcha: value));
    }
  }

  void editLimit(String input) {
    final current = _editable();
    if (current != null) {
      emit(current.copyWith(limitInput: input));
    }
  }

  BookingProtectionLoaded? _editable() {
    final current = state;
    return current is BookingProtectionLoaded &&
            !current.submission.isInProgress
        ? current
        : null;
  }

  Future<void> save() async {
    final current = state;
    if (current is! BookingProtectionLoaded || !current.canSave) {
      return;
    }
    _revision++;
    emit(current.copyWith(submission: const SubmissionInProgress()));
    try {
      final saved = await _repository.save(
        current.saved.copyWith(
          captcha: current.captcha,
          hourlyLimit: current.limit,
        ),
        base: current.saved,
      );
      emit(
        _withServer(
          BookingProtectionLoaded.of(
            saved,
            submission: SubmissionSucceeded(saved),
          ),
        ),
      );
    } on Failure catch (failure) {
      emit(
        _withServer(current.copyWith(submission: SubmissionFailed.of(failure))),
      );
    }
  }
}
