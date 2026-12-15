import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/pagination/paged_result.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/check_out_preview.dart';
import '../domain/entities/check_out_receipt.dart';
import '../domain/entities/open_session.dart';
import '../domain/repositories/check_out_repository.dart';
import 'check_out_vehicle.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class CheckOutState extends Equatable {
  const CheckOutState();

  @override
  List<Object?> get props => const [];
}

final class CheckOutInitial extends CheckOutState {
  const CheckOutInitial();
}

final class CheckOutLoading extends CheckOutState {
  const CheckOutLoading();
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
    this.submission = const SubmissionIdle(),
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
  final Submission submission;

  bool get hasMore => total != null && total! > sessions.length;

  String plateOf(OpenSession session) =>
      session.plate.isEmpty ? 'Vehicle #${session.vehicleId}' : session.plate;

  static Map<int, String> _indexPlates(List<OpenSession> sessions) => {
    for (final session in sessions)
      if (session.plate.isNotEmpty) session.vehicleId: session.plate,
  };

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
  const CheckOutFailure(this.message, {this.failure});

  CheckOutFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

/// Check-out flow: paginated open sessions (each with its plate),
/// debounced plate search, and closing a session without ever dropping the
/// list (the outcome is reported through [CheckOutLoaded.submission]).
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
  int _searchToken = 0;

  Future<void> loadOpenSessions() async {
    _searchToken++;
    emit(const CheckOutLoading());
    try {
      final page = await _firstPage();
      _loadedCount = page.items.length;
      emit(CheckOutLoaded(sessions: page.items, total: page.total));
    } on Failure catch (failure) {
      emit(CheckOutFailure.of(failure));
    }
  }

  Future<void> loadMore() async {
    final current = state;
    if (current is! CheckOutLoaded || !current.hasMore || current.loadingMore) {
      return;
    }
    emit(current.copyWith(loadingMore: true));
    try {
      final page = await _repository.listOpenSessions(
        offset: _loadedCount,
        limit: pageSize,
        plate: current.query.trim().isEmpty ? null : current.query.trim(),
      );
      _loadedCount += page.items.length;
      emit(
        _latest(current).copyWith(
          sessions: [...current.sessions, ...page.items],
          total: page.total,
          loadingMore: false,
        ),
      );
    } on Failure catch (failure) {
      emit(
        _latest(current).copyWith(
          loadingMore: false,
          submission: SubmissionFailed.of(failure),
        ),
      );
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

  Future<void> checkOut(
    int sessionId, {
    String paymentMethod = 'cash',
    int discountAmount = 0,
    String? discountReason,
    bool lostTicket = false,
    String? lostTicketReason,
    String? cardType,
    int? cashReceived,
  }) async {
    final current = state;
    if (current is! CheckOutLoaded || current.submission.isInProgress) {
      return;
    }
    emit(current.copyWith(submission: const SubmissionInProgress()));
    final session = _sessionById(current, sessionId);
    try {
      final receipt = await _checkOutVehicle(
        sessionId,
        paymentMethod: paymentMethod,
        discountAmount: discountAmount,
        discountReason: discountReason,
        lostTicket: lostTicket,
        lostTicketReason: lostTicketReason,
        cardType: cardType,
        cashReceived: cashReceived,
        plate: session?.plate,
        entryTime: session?.entryTime,
      );
      emit(
        _latest(current).copyWith(
          sessions: await _sessionsAfterCheckOut(sessionId),
          submission: SubmissionSucceeded<CheckOutReceipt>(receipt),
        ),
      );
    } on Failure catch (failure) {
      emit(_latest(current).copyWith(submission: SubmissionFailed.of(failure)));
    } catch (_) {
      emit(
        _latest(current).copyWith(
          submission: SubmissionFailed.of(
            const ValidationFailure('', ClientFailureCodes.unexpected),
          ),
        ),
      );
    }
  }

  @override
  Future<void> close() {
    _searchTimer?.cancel();
    return super.close();
  }

  Future<void> _applySearch(String query) async {
    final current = state;
    if (isClosed || current is! CheckOutLoaded) {
      return;
    }
    final token = ++_searchToken;
    final trimmed = query.trim();
    emit(current.copyWith(query: query, loadingMore: true));
    try {
      final page = await _repository.listOpenSessions(
        offset: 0,
        limit: pageSize,
        plate: trimmed.isEmpty ? null : trimmed,
      );
      if (isClosed || token != _searchToken) {
        return;
      }
      _loadedCount = page.items.length;
      emit(
        current.copyWith(
          sessions: page.items,
          query: query,
          total: page.total,
          loadingMore: false,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || token != _searchToken) {
        return;
      }
      emit(
        current.copyWith(
          loadingMore: false,
          submission: SubmissionFailed.of(failure),
        ),
      );
    }
  }

  CheckOutLoaded _latest(CheckOutLoaded fallback) {
    final current = state;
    return current is CheckOutLoaded ? current : fallback;
  }

  Future<PagedResult<OpenSession>> _firstPage({String? plate}) =>
      _repository.listOpenSessions(offset: 0, limit: pageSize, plate: plate);

  OpenSession? _sessionById(CheckOutLoaded state, int sessionId) {
    for (final session in state.sessions) {
      if (session.id == sessionId) {
        return session;
      }
    }
    return null;
  }

  /// Refetches the first page; offline (queued check-out) the closed session
  /// is simply removed from what is on screen.
  Future<List<OpenSession>> _sessionsAfterCheckOut(int sessionId) async {
    final current = state;
    final query = current is CheckOutLoaded ? current.query.trim() : '';
    try {
      final items = (await _firstPage(plate: query.isEmpty ? null : query))
          .items;
      _loadedCount = items.length;
      return items;
    } on Failure {
      final sessions = current is CheckOutLoaded
          ? current.sessions
          : const <OpenSession>[];
      return [
        for (final s in sessions)
          if (s.id != sessionId) s,
      ];
    }
  }
}
