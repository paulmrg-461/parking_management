import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/pagination/paged_result.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/write_attempt.dart';
import '../domain/entities/check_out_preview.dart';
import '../domain/entities/check_out_receipt.dart';
import '../domain/entities/open_session.dart';
import '../domain/entities/submitted_charge.dart';
import '../domain/repositories/check_out_repository.dart';
import 'check_out_vehicle.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class CheckOutState extends Equatable {
  const CheckOutState({this.submission = const SubmissionIdle()});

  /// Outcome of the last check-out, orthogonal to the list: a session can be
  /// charged (and its result announced) while the list loads or failed.
  final Submission submission;

  CheckOutState withSubmission(Submission submission);

  @override
  List<Object?> get props => [submission];
}

final class CheckOutInitial extends CheckOutState {
  const CheckOutInitial({super.submission});

  @override
  CheckOutInitial withSubmission(Submission submission) =>
      CheckOutInitial(submission: submission);
}

final class CheckOutLoading extends CheckOutState {
  const CheckOutLoading({super.submission});

  @override
  CheckOutLoading withSubmission(Submission submission) =>
      CheckOutLoading(submission: submission);
}

/// Loaded sessions plus everything the page renders, precomputed here:
/// [plates] (vehicleId → plate, O(1) per row) and [visible] (search result).
/// Plates come with each [OpenSession] (`open_sessions_view.plate`), so no
/// vehicles list is downloaded.
final class CheckOutLoaded extends CheckOutState {
  CheckOutLoaded({
    required this.sessions,
    this.query = '',
    List<OpenSession>? visible,
    this.total,
    this.loadingMore = false,
    super.submission,
  }) : visible = visible ?? sessions,
       plates = _indexPlates(sessions);

  final List<OpenSession> sessions;

  /// vehicleId → plate for every loaded session that has one. Kept for the
  /// page; prefer [plateOf] (or `session.plate`) in new code.
  final Map<int, String> plates;
  final String query;
  final List<OpenSession> visible;
  final int? total;
  final bool loadingMore;

  bool get hasMore => total != null && total! > sessions.length;

  String plateOf(OpenSession session) =>
      session.plate.isEmpty ? 'Vehicle #${session.vehicleId}' : session.plate;

  static Map<int, String> _indexPlates(List<OpenSession> sessions) => {
    for (final session in sessions)
      if (session.plate.isNotEmpty) session.vehicleId: session.plate,
  };

  @override
  CheckOutLoaded withSubmission(Submission submission) =>
      copyWith(submission: submission);

  CheckOutLoaded copyWith({
    List<OpenSession>? sessions,
    String? query,
    int? total,
    bool? loadingMore,
    Submission? submission,
  }) {
    final nextSessions = sessions ?? this.sessions;
    final nextQuery = query ?? this.query;
    return CheckOutLoaded(
      sessions: nextSessions,
      query: nextQuery,
      visible: _filter(nextSessions, nextQuery),
      total: total ?? this.total,
      loadingMore: loadingMore ?? this.loadingMore,
      submission: submission ?? this.submission,
    );
  }

  List<OpenSession> _filter(List<OpenSession> all, String rawQuery) {
    final query = rawQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return all;
    }
    return [
      for (final session in all)
        if (plateOf(session).toLowerCase().contains(query)) session,
    ];
  }

  @override
  List<Object?> get props => [
    sessions,
    query,
    visible,
    total,
    loadingMore,
    submission,
  ];
}

final class CheckOutFailure extends CheckOutState {
  const CheckOutFailure(this.message, {this.failure, super.submission});

  CheckOutFailure.of(Failure failure, {Submission? submission})
    : this(
        failure.message,
        failure: failure,
        submission: submission ?? const SubmissionIdle(),
      );

  final String message;
  final Failure? failure;

  @override
  CheckOutFailure withSubmission(Submission submission) =>
      CheckOutFailure(message, failure: failure, submission: submission);

  @override
  List<Object?> get props => [message, failure?.code, submission];
}

/// Check-out flow: paginated open sessions (each with its plate),
/// debounced plate search, and closing a session without ever dropping the
/// list (the outcome is reported through [CheckOutState.submission]).
class CheckOutCubit extends ResilientCubit<CheckOutState> {
  CheckOutCubit(
    this._checkOutVehicle,
    this._repository, {
    this.searchDebounce = const Duration(milliseconds: 300),
    this.pageSize = defaultPageSize,
  }) : super(const CheckOutInitial());

  final CheckOutVehicle _checkOutVehicle;
  final CheckOutRepository _repository;
  final Duration searchDebounce;
  final int pageSize;
  Timer? _searchTimer;

  /// Server offset already fetched. Never derive it from `sessions.length`:
  /// removing a closed row would shift it and duplicate/skip the next page.
  int _loadedCount = 0;

  /// Version of the list on screen: a load, a search or the refresh after a
  /// check-out starts a new one, and answers of older versions are dropped.
  int _listToken = 0;

  /// Latest query applied, kept while there is no list to show it on.
  String _query = '';

  /// Loads the first page of the latest query. A check-out in progress goes
  /// on, so its submission (and the double-charge guard) is kept.
  Future<void> loadOpenSessions() async {
    final token = ++_listToken;
    emit(CheckOutLoading(submission: state.submission));
    try {
      final page = await _page(offset: 0, query: _query);
      if (token == _listToken) {
        _showLoaded(page, state.submission);
      }
    } on Failure catch (failure) {
      if (token == _listToken) {
        emit(CheckOutFailure.of(failure, submission: state.submission));
      }
    }
  }

  Future<void> loadMore() async {
    final current = state;
    if (current is! CheckOutLoaded || !current.hasMore || current.loadingMore) {
      return;
    }
    final token = _listToken;
    emit(current.copyWith(loadingMore: true));
    try {
      final page = await _page(offset: _loadedCount, query: current.query);
      if (token == _listToken) {
        _appendPage(page, current);
      }
    } on Failure catch (failure) {
      if (token == _listToken) {
        _reportListFailure(failure, current);
      }
    }
  }

  /// Filters by plate after [searchDebounce]; typing never rebuilds the
  /// page itself, only the list once the query settles.
  void search(String query) {
    _searchTimer?.cancel();
    _searchTimer = Timer(searchDebounce, () => _applySearch(query));
  }

  /// Finds the single open session for a scanned/typed plate using the server
  /// filter (the local page may not hold every session). Returns `null` when
  /// there is no open session or the plate matches more than one.
  Future<OpenSession?> resolvePlate(String rawPlate) async {
    final plate = rawPlate.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (plate.isEmpty) {
      return null;
    }
    try {
      final page = await _repository.listOpenSessions(
        offset: 0,
        limit: 2,
        plate: plate,
      );
      return page.items.length == 1 ? page.items.first : null;
    } on Failure {
      return null;
    }
  }

  /// Best effort: a failed preview opens the dialog without an estimate.
  Future<CheckOutPreview?> preview(int sessionId) async {
    try {
      return await _repository.preview(sessionId);
    } on Failure {
      return null;
    }
  }

  /// True only when the server says so, never because it could not answer.
  Future<bool> isAlreadyClosed(int sessionId) async {
    try {
      await _repository.preview(sessionId);
      return false;
    } on Failure catch (failure) {
      return failure.code == _alreadyClosed;
    }
  }

  /// See [CheckOutRepository.storedReceipt].
  Future<CheckOutReceipt> storedReceipt(SubmittedCharge charge) =>
      _repository.storedReceipt(charge);

  /// Closes a session and returns its outcome, or `null` when it was ignored
  /// because another check-out is in progress. It does not need the list;
  /// [session] gives the plate and entry time of a row that is not on it, and
  /// [onAlreadyClosed] may still find the receipt of a session that turns out
  /// to be closed (it rethrows the refusal otherwise).
  Future<Submission?> checkOut(
    int sessionId, {
    required WriteAttempt attempt,
    String paymentMethod = 'cash',
    int discountAmount = 0,
    String? discountReason,
    bool lostTicket = false,
    String? lostTicketReason,
    String? cardType,
    int? cashReceived,
    OpenSession? session,
    Future<CheckOutReceipt> Function(Failure refusal)? onAlreadyClosed,
  }) {
    final row = session ?? _sessionById(sessionId);
    return settle(sessionId, () async {
      try {
        return await _checkOutVehicle(
          sessionId,
          attempt: attempt,
          paymentMethod: paymentMethod,
          discountAmount: discountAmount,
          discountReason: discountReason,
          lostTicket: lostTicket,
          lostTicketReason: lostTicketReason,
          cardType: cardType,
          cashReceived: cashReceived,
          plate: row?.plate,
          entryTime: row?.entryTime,
        );
      } on Failure catch (refusal) {
        if (onAlreadyClosed == null || refusal.code != _alreadyClosed) {
          rethrow;
        }
        return await onAlreadyClosed(refusal);
      }
    });
  }

  /// Runs [obtainReceipt] as the check-out in progress and reports it like
  /// [checkOut].
  Future<Submission?> settle(
    int sessionId,
    Future<CheckOutReceipt> Function() obtainReceipt,
  ) async {
    if (state.submission.isInProgress) {
      return null;
    }
    emit(state.withSubmission(const SubmissionInProgress()));
    try {
      final receipt = await obtainReceipt();
      final submission = SubmissionSucceeded<CheckOutReceipt>(receipt);
      await _refreshAfterCheckOut(sessionId, submission);
      return submission;
    } on Failure catch (failure) {
      return _reportRejected(failure);
    } catch (error, stackTrace) {
      reportUnexpected(error, stackTrace);
      return _reportRejected(_unexpected);
    }
  }

  static const _alreadyClosed = 'SessionAlreadyClosedError';

  static const _unexpected = ValidationFailure(
    '',
    ClientFailureCodes.unexpected,
  );

  Submission _reportRejected(Failure failure) {
    final submission = SubmissionFailed.of(failure);
    emit(state.withSubmission(submission));
    return submission;
  }

  @override
  Future<void> close() {
    _searchTimer?.cancel();
    return super.close();
  }

  Future<void> _applySearch(String query) async {
    final current = state;
    if (isClosed) {
      return;
    }
    _query = query;
    if (current is! CheckOutLoaded) {
      // Nothing on screen to filter: (re)start the load with this query.
      await loadOpenSessions();
      return;
    }
    final token = ++_listToken;
    emit(current.copyWith(query: query, loadingMore: true));
    try {
      final page = await _page(offset: 0, query: query);
      if (token == _listToken) {
        _showLoaded(page, state.submission);
      }
    } on Failure catch (failure) {
      if (token == _listToken) {
        _reportListFailure(failure, current);
      }
    }
  }

  void _showLoaded(PagedResult<OpenSession> page, Submission submission) {
    _loadedCount = page.items.length;
    final loaded = CheckOutLoaded(
      sessions: page.items,
      total: page.total,
      submission: submission,
    );
    // copyWith also filters locally by the query.
    emit(loaded.copyWith(query: _query));
  }

  void _appendPage(PagedResult<OpenSession> page, CheckOutLoaded fallback) {
    final latest = _latest(fallback);
    _loadedCount += page.items.length;
    emit(
      latest.copyWith(
        sessions: [...latest.sessions, ...page.items],
        total: page.total,
        loadingMore: false,
      ),
    );
  }

  /// A list error never overwrites a check-out in progress: that would
  /// release the double-charge guard while the payment is still running.
  void _reportListFailure(Failure failure, CheckOutLoaded fallback) {
    final latest = _latest(fallback);
    emit(
      latest.copyWith(
        loadingMore: false,
        submission: latest.submission.isInProgress
            ? latest.submission
            : SubmissionFailed.of(failure),
      ),
    );
  }

  /// The state as it is NOW: what happened during an `await` (the outcome of
  /// a check-out, a newer query) must not be undone by an older snapshot.
  CheckOutLoaded _latest(CheckOutLoaded fallback) {
    final current = state;
    return current is CheckOutLoaded ? current : fallback;
  }

  Future<PagedResult<OpenSession>> _page({
    required int offset,
    String query = '',
  }) {
    final plate = query.trim();
    return _repository.listOpenSessions(
      offset: offset,
      limit: pageSize,
      plate: plate.isEmpty ? null : plate,
    );
  }

  OpenSession? _sessionById(int sessionId) {
    final current = state;
    if (current is! CheckOutLoaded) {
      return null;
    }
    for (final session in current.sessions) {
      if (session.id == sessionId) {
        return session;
      }
    }
    return null;
  }

  /// Refetches the first page and reports the paid [submission]. Offline
  /// (queued check-out), or when a newer load or search is already fetching
  /// the list, the closed session is simply removed from what is on screen.
  Future<void> _refreshAfterCheckOut(
    int sessionId,
    Submission submission,
  ) async {
    final token = ++_listToken;
    final (page, failure) = await _pageOrFailure();
    if (token != _listToken) {
      emit(_withoutSession(sessionId).withSubmission(submission));
      return;
    }
    // Drops a page requested during the refresh: it extends the old list.
    _listToken++;
    if (page != null) {
      _showLoaded(page, submission);
      return;
    }
    emit(switch (_withoutSession(sessionId)) {
      final CheckOutLoaded loaded => loaded.copyWith(
        loadingMore: false,
        submission: submission,
      ),
      // The load this refresh replaced will not answer: offer the retry.
      _ => CheckOutFailure.of(failure ?? _unexpected, submission: submission),
    });
  }

  /// The payment is already recorded: no list error may report it failed.
  Future<(PagedResult<OpenSession>?, Failure?)> _pageOrFailure() async {
    try {
      return (await _page(offset: 0, query: _query), null);
    } on Failure catch (failure) {
      return (null, failure);
    } catch (error, stackTrace) {
      reportUnexpected(error, stackTrace);
      return (null, _unexpected);
    }
  }

  CheckOutState _withoutSession(int sessionId) {
    final current = state;
    return current is! CheckOutLoaded
        ? current
        : current.copyWith(
            sessions: [
              for (final session in current.sessions)
                if (session.id != sessionId) session,
            ],
          );
  }
}
