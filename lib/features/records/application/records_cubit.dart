import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../domain/entities/session_record.dart';
import '../domain/repositories/record_repository.dart';

enum RecordsStatus { initial, loading, loaded, failure }

class RecordsState extends Equatable {
  const RecordsState({
    this.status = RecordsStatus.initial,
    this.records = const [],
    this.total = 0,
    this.query = '',
    this.from,
    this.to,
    this.loadingMore = false,
    this.failure,
    this.actionFailure,
  });

  final RecordsStatus status;
  final List<SessionRecord> records;
  final int total;
  final String query;

  /// Inclusive business-date range (`null` = every date).
  final DateTime? from;
  final DateTime? to;
  final bool loadingMore;

  /// Why the list itself could not be loaded ([RecordsStatus.failure]).
  final Failure? failure;

  /// Why the last page or export failed; the list on screen stays.
  final Failure? actionFailure;

  bool get hasMore => records.length < total;

  /// Both failures belong to one attempt: they are dropped unless given.
  RecordsState copyWith({
    RecordsStatus? status,
    List<SessionRecord>? records,
    int? total,
    String? query,
    DateTime? from,
    DateTime? to,
    bool clearRange = false,
    bool? loadingMore,
    Failure? failure,
    Failure? actionFailure,
  }) => RecordsState(
    status: status ?? this.status,
    records: records ?? this.records,
    total: total ?? this.total,
    query: query ?? this.query,
    from: clearRange ? null : (from ?? this.from),
    to: clearRange ? null : (to ?? this.to),
    loadingMore: loadingMore ?? this.loadingMore,
    failure: failure,
    actionFailure: actionFailure,
  );

  @override
  List<Object?> get props => [
    status,
    records,
    total,
    query,
    from,
    to,
    loadingMore,
    failure,
    actionFailure,
  ];
}

/// The rows of an export, newest first, and how many match the filter.
class RecordsExport {
  const RecordsExport(this.rows, this.total);

  final List<SessionRecord> rows;
  final int total;

  bool get isPartial => rows.length < total;
}

/// Activity log: latest sessions with a debounced plate filter and paging.
class RecordsCubit extends ResilientCubit<RecordsState> {
  RecordsCubit(
    this._repository, {
    this.searchDebounce = const Duration(milliseconds: 300),
    this.pageSize = 50,
  }) : super(const RecordsState());

  final RecordRepository _repository;
  final Duration searchDebounce;
  final int pageSize;
  Timer? _timer;
  int _token = 0;

  Future<void> load({String? query}) async {
    final term = query ?? state.query;
    final token = ++_token;
    emit(
      state.copyWith(
        status: RecordsStatus.loading,
        query: term,
        loadingMore: false,
      ),
    );
    try {
      final page = await _repository.list(
        plate: term,
        from: state.from,
        to: state.to,
        limit: pageSize,
      );
      if (isClosed || token != _token) {
        return;
      }
      emit(
        RecordsState(
          status: RecordsStatus.loaded,
          records: page.items,
          total: page.total,
          query: term,
          from: state.from,
          to: state.to,
        ),
      );
    } on Failure catch (failure) {
      if (isClosed || token != _token) {
        return;
      }
      emit(state.copyWith(status: RecordsStatus.failure, failure: failure));
    }
  }

  void search(String query) {
    _timer?.cancel();
    _timer = Timer(searchDebounce, () => load(query: query));
  }

  /// `null` clears the range; otherwise both ends are inclusive.
  Future<void> setRange(DateTime? from, DateTime? to) async {
    if (from == null || to == null) {
      emit(state.copyWith(status: RecordsStatus.loading, clearRange: true));
    } else {
      emit(state.copyWith(status: RecordsStatus.loading, from: from, to: to));
    }
    await load();
  }

  /// The newest [max] rows of the current filter (for CSV/PDF), paging
  /// server-side.
  Future<RecordsExport?> exportAll({int max = 2000}) async {
    // By id: a check-in during the export moves every row one place down, and
    // the next page repeats the last one.
    final rows = <int, SessionRecord>{};
    // The filter may change on screen while the export is still paging.
    final filter = state;
    var offset = 0;
    var total = 0;
    try {
      while (offset < max) {
        final page = await _repository.list(
          plate: filter.query,
          from: filter.from,
          to: filter.to,
          offset: offset,
          limit: 200,
        );
        for (final row in page.items) {
          rows.putIfAbsent(row.id, () => row);
        }
        offset += page.items.length;
        total = page.total;
        if (offset >= total || page.items.isEmpty) {
          total = rows.length;
          break;
        }
      }
      return RecordsExport(rows.values.toList(), total);
    } on Failure catch (failure) {
      _reportActionFailure(failure, loadingMore: state.loadingMore);
      return null;
    }
  }

  Future<void> loadMore() async {
    if (state.status != RecordsStatus.loaded ||
        state.loadingMore ||
        !state.hasMore) {
      return;
    }
    final token = _token;
    emit(state.copyWith(loadingMore: true));
    try {
      final page = await _repository.list(
        plate: state.query,
        from: state.from,
        to: state.to,
        offset: state.records.length,
        limit: pageSize,
      );
      if (isClosed || token != _token) {
        return;
      }
      emit(
        state.copyWith(
          records: _append(state.records, page.items),
          total: page.total,
          loadingMore: false,
        ),
      );
    } on Failure catch (failure) {
      if (!isClosed && token == _token) {
        _reportActionFailure(failure, loadingMore: false);
      }
    }
  }

  /// New entries shift the pages, so a page may repeat rows already listed.
  static List<SessionRecord> _append(
    List<SessionRecord> records,
    List<SessionRecord> page,
  ) {
    final known = {for (final record in records) record.id};
    return [...records, ...page.where((record) => known.add(record.id))];
  }

  /// Drops the previous action failure first, so an equal one is a change
  /// again and gets announced.
  void _reportActionFailure(Failure failure, {required bool loadingMore}) {
    final cleared = state.copyWith(
      loadingMore: loadingMore,
      failure: state.failure,
    );
    emit(cleared);
    emit(cleared.copyWith(failure: state.failure, actionFailure: failure));
  }

  @override
  Future<void> close() {
    _timer?.cancel();
    return super.close();
  }
}
