import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/category.dart';
import '../domain/repositories/category_repository.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class CategoriesState extends Equatable {
  const CategoriesState();

  @override
  List<Object?> get props => const [];
}

final class CategoriesInitial extends CategoriesState {
  const CategoriesInitial();
}

final class CategoriesLoading extends CategoriesState {
  const CategoriesLoading();
}

final class CategoriesLoaded extends CategoriesState {
  const CategoriesLoaded(
    this.categories, {
    this.submission = const SubmissionIdle(),
  });

  final List<Category> categories;
  final Submission submission;

  CategoriesLoaded copyWith({
    List<Category>? categories,
    Submission? submission,
  }) => CategoriesLoaded(
    categories ?? this.categories,
    submission: submission ?? this.submission,
  );

  CategoriesLoaded withCategory(Category updated) => copyWith(
    categories: [
      for (final category in categories)
        category.id == updated.id ? updated : category,
    ],
  );

  @override
  List<Object?> get props => [categories, submission];
}

/// The list itself could not be loaded (action errors never land here).
final class CategoriesFailure extends CategoriesState {
  const CategoriesFailure(this.message, {this.failure});

  CategoriesFailure.of(Failure failure)
    : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

class CategoriesCubit extends ResilientCubit<CategoriesState>
    with SingleFlight<CategoriesState> {
  CategoriesCubit(this._repository) : super(const CategoriesInitial());

  final CategoryRepository _repository;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  Future<void> load() async {
    final token = ++_listToken;
    emit(const CategoriesLoading());
    try {
      final categories = await _repository.list();
      if (token == _listToken) {
        emit(CategoriesLoaded(categories));
      }
    } on Failure catch (failure) {
      if (token == _listToken) {
        emit(CategoriesFailure.of(failure));
      }
    }
  }

  Future<void> create(String name) =>
      _submit(() => _repository.create(name), (loaded, _) => loaded);

  Future<void> rename(Category category, String name) async {
    final id = category.id;
    if (id != null) {
      await _submit(
        () => _repository.update(id, name),
        (loaded, updated) => loaded.withCategory(updated),
      );
    }
  }

  Future<void> setCapacity(Category category, int capacity) async {
    final id = category.id;
    if (id != null) {
      await _submit(
        () => _repository.setCapacity(id, capacity),
        (loaded, updated) => loaded.withCategory(updated),
      );
    }
  }

  Future<void> delete(Category category) async {
    final id = category.id;
    if (id == null) {
      return;
    }
    await _submit(
      () async {
        await _repository.delete(id);
        return id;
      },
      (loaded, id) => loaded.copyWith(
        categories: [
          for (final item in loaded.categories)
            if (item.id != id) item,
        ],
      ),
    );
  }

  /// Keeps the list on screen while [write] runs and reports the outcome as
  /// soon as it is committed ([apply] reflects its answer). The refresh is
  /// best effort: its failure never turns a saved change into an error.
  Future<void> _submit<T extends Object>(
    Future<T> Function() write,
    CategoriesLoaded Function(CategoriesLoaded loaded, T result) apply,
  ) async {
    final current = state;
    if (current is! CategoriesLoaded) {
      return;
    }
    final committed = await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final result = await write();
        emit(
          apply(
            latestOr(current),
            result,
          ).copyWith(submission: const SubmissionIdle()),
        );
        return true;
      } on Failure catch (failure) {
        emit(
          latestOr(current).copyWith(submission: SubmissionFailed.of(failure)),
        );
        return false;
      }
    });
    if (committed ?? false) {
      await _refresh();
    }
  }

  Future<void> _refresh() async {
    final token = ++_listToken;
    try {
      final categories = await _repository.list();
      final latest = state;
      if (token == _listToken && latest is CategoriesLoaded) {
        emit(latest.copyWith(categories: categories));
      }
    } on Failure {
      // Keep the list on screen; the next load refreshes it.
    }
  }
}
