import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/fiscal_customer.dart';
import '../domain/entities/fiscal_document.dart';
import '../domain/entities/fiscal_resolution.dart';
import '../domain/entities/fiscal_settings.dart';
import '../domain/repositories/invoicing_repository.dart';

sealed class InvoicingState extends Equatable {
  const InvoicingState();

  @override
  List<Object?> get props => const [];
}

final class InvoicingInitial extends InvoicingState {
  const InvoicingInitial();
}

final class InvoicingLoading extends InvoicingState {
  const InvoicingLoading();
}

final class InvoicingLoaded extends InvoicingState {
  const InvoicingLoaded({
    required this.settings,
    required this.resolutions,
    required this.documents,
    this.total = 0,
    this.statusFilter,
    this.submission = const SubmissionIdle(),
  });

  final FiscalSettings settings;
  final List<FiscalResolution> resolutions;
  final List<FiscalDocument> documents;
  final int total;
  final FiscalStatus? statusFilter;
  final Submission submission;

  bool get hasMore => documents.length < total;

  InvoicingLoaded copyWith({
    FiscalSettings? settings,
    List<FiscalResolution>? resolutions,
    List<FiscalDocument>? documents,
    int? total,
    FiscalStatus? statusFilter,
    bool clearFilter = false,
    Submission? submission,
  }) => InvoicingLoaded(
    settings: settings ?? this.settings,
    resolutions: resolutions ?? this.resolutions,
    documents: documents ?? this.documents,
    total: total ?? this.total,
    statusFilter: clearFilter ? null : (statusFilter ?? this.statusFilter),
    submission: submission ?? this.submission,
  );

  @override
  List<Object?> get props => [
    settings,
    resolutions,
    documents,
    total,
    statusFilter,
    submission,
  ];
}

final class InvoicingFailure extends InvoicingState {
  const InvoicingFailure(this.message, {this.failure});

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

/// Admin screen: issuer data, resolutions and the outbox list.
class InvoicingCubit extends ResilientCubit<InvoicingState>
    with SingleFlight<InvoicingState> {
  InvoicingCubit(this._repository) : super(const InvoicingInitial());

  static const pageSize = 50;

  final InvoicingRepository _repository;

  /// Filter last asked for; the state follows when its documents arrive.
  FiscalStatus? _filter;

  /// Latest first-page request: older answers are dropped.
  int _documentsToken = 0;

  /// The list a next page is being loaded for.
  List<FiscalDocument>? _paging;

  Future<void> load() async {
    final token = ++_documentsToken;
    _filter = null;
    emit(const InvoicingLoading());
    try {
      final settings = await _repository.settings();
      final resolutions = await _repository.resolutions();
      final page = await _repository.documents(limit: pageSize);
      if (token != _documentsToken) {
        return;
      }
      emit(
        InvoicingLoaded(
          settings: settings,
          resolutions: resolutions,
          documents: page.items,
          total: page.total ?? page.items.length,
        ),
      );
    } on Failure catch (failure) {
      if (token == _documentsToken) {
        emit(InvoicingFailure(failure.message, failure: failure));
      }
    }
  }

  Future<void> filterBy(FiscalStatus? status) async {
    if (state is! InvoicingLoaded) {
      return;
    }
    _filter = status;
    await _readDocuments(onFailure: _reportReadFailure);
  }

  /// The page is only appended to the list it was asked for: a filter or a
  /// refresh that landed meanwhile makes it useless.
  Future<void> loadMore() async {
    final current = state;
    if (current is! InvoicingLoaded ||
        !current.hasMore ||
        identical(_paging, current.documents)) {
      return;
    }
    final documents = _paging = current.documents;
    try {
      final page = await _repository.documents(
        status: current.statusFilter,
        limit: pageSize,
        offset: documents.length,
      );
      final latest = state;
      if (latest is InvoicingLoaded && identical(latest.documents, documents)) {
        emit(
          latest.copyWith(
            documents: [...documents, ...page.items],
            total: page.total ?? latest.total,
          ),
        );
      }
    } on Failure catch (failure) {
      if (identical(_paging, documents)) {
        _reportReadFailure(failure);
      }
    } finally {
      if (identical(_paging, documents)) {
        _paging = null;
      }
    }
  }

  Future<void> saveSettings(FiscalSettings settings) => _submit(
    () => _repository.saveSettings(settings),
    (loaded, saved) => loaded.copyWith(settings: saved),
  );

  Future<void> saveResolution(FiscalResolution resolution) async {
    final committed = await _submit(
      () => _repository.saveResolution(resolution),
      (loaded, saved) => loaded.copyWith(
        resolutions: [
          for (final item in loaded.resolutions)
            if (item.id != saved.id) item,
          saved,
        ],
      ),
    );
    if (committed) {
      await _refreshResolutions();
    }
  }

  Future<void> retry(int id, {FiscalCustomer? customer}) =>
      _submitDocument(() => _repository.retry(id, customer: customer));

  Future<void> requestCreditNote(int id, String reason) async {
    final current = state;
    if (current is! InvoicingLoaded || isWriting) {
      return;
    }
    if (reason.trim().length < 3) {
      emit(
        current.copyWith(
          submission: const SubmissionFailed('Invoicing reason required'),
        ),
      );
      return;
    }
    await _submitDocument(
      () => _repository.requestCreditNote(id, reason.trim()),
    );
  }

  Future<void> _submitDocument(
    Future<FiscalDocSummary> Function() write,
  ) async {
    if (await _submit(write, (loaded, _) => loaded)) {
      await _readDocuments();
    }
  }

  /// Reports the outcome as soon as [write] is committed (fiscal numbers are
  /// spent: a failed refresh must not invite a second try). Answers whether
  /// it was committed; [apply] reflects its answer.
  Future<bool> _submit<T extends Object>(
    Future<T> Function() write,
    InvoicingLoaded Function(InvoicingLoaded loaded, T result) apply,
  ) async {
    final current = state;
    if (current is! InvoicingLoaded) {
      return false;
    }
    final committed = await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final result = await write();
        emit(
          apply(
            latestOr(current),
            result,
          ).copyWith(submission: SubmissionSucceeded<T>(result)),
        );
        return true;
      } on Failure catch (failure) {
        emit(
          latestOr(current).copyWith(submission: SubmissionFailed.of(failure)),
        );
        return false;
      }
    });
    return committed ?? false;
  }

  /// First page of the asked filter. Without [onFailure] it is best effort
  /// and keeps the documents on screen.
  Future<void> _readDocuments({void Function(Failure)? onFailure}) async {
    final token = ++_documentsToken;
    final filter = _filter;
    try {
      final page = await _repository.documents(status: filter, limit: pageSize);
      final latest = state;
      if (token != _documentsToken || latest is! InvoicingLoaded) {
        return;
      }
      emit(
        latest.copyWith(
          documents: page.items,
          total: page.total ?? page.items.length,
          statusFilter: filter,
          clearFilter: filter == null,
        ),
      );
    } on Failure catch (failure) {
      final latest = state;
      if (token == _documentsToken && latest is InvoicingLoaded) {
        _filter = latest.statusFilter;
        onFailure?.call(failure);
      }
    }
  }

  /// Best effort: the saved resolution is already on the list.
  Future<void> _refreshResolutions() async {
    try {
      final resolutions = await _repository.resolutions();
      final latest = state;
      if (latest is InvoicingLoaded) {
        emit(latest.copyWith(resolutions: resolutions));
      }
    } on Failure {
      // Keep the list on screen; the next load refreshes it.
    }
  }

  /// While a write runs the submission belongs to it: a failed read must not
  /// look like its outcome.
  void _reportReadFailure(Failure failure) {
    final latest = state;
    if (latest is InvoicingLoaded && !isWriting) {
      emit(latest.copyWith(submission: SubmissionFailed.of(failure)));
    }
  }
}
