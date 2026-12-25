import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../categories/domain/entities/category.dart';
import '../../categories/domain/repositories/category_repository.dart';
import '../domain/commands/create_tariff_command.dart';
import '../domain/commands/update_tariff_command.dart';
import '../domain/entities/tariff.dart';
import '../domain/repositories/tariff_repository.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class TariffsState extends Equatable {
  const TariffsState();

  @override
  List<Object?> get props => const [];
}

final class TariffsInitial extends TariffsState {
  const TariffsInitial();
}

final class TariffsLoading extends TariffsState {
  const TariffsLoading();
}

/// Tariffs plus the categories for the create form and a precomputed
/// categoryId → name map (O(1) per row).
final class TariffsLoaded extends TariffsState {
  const TariffsLoaded({
    required this.tariffs,
    this.categories = const [],
    this.categoryNames = const {},
    this.submission = const SubmissionIdle(),
  });

  final List<Tariff> tariffs;
  final List<Category> categories;
  final Map<int, String> categoryNames;
  final Submission submission;

  String categoryNameOf(Tariff tariff) =>
      categoryNames[tariff.categoryId] ?? 'Category ${tariff.categoryId}';

  TariffsLoaded copyWith({List<Tariff>? tariffs, Submission? submission}) =>
      TariffsLoaded(
        tariffs: tariffs ?? this.tariffs,
        categories: categories,
        categoryNames: categoryNames,
        submission: submission ?? this.submission,
      );

  @override
  List<Object?> get props => [tariffs, categories, categoryNames, submission];
}

/// The list itself could not be loaded (action errors never land here).
final class TariffsFailure extends TariffsState {
  const TariffsFailure(this.message, {this.failure});

  TariffsFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

class TariffsCubit extends ResilientCubit<TariffsState>
    with SingleFlight<TariffsState> {
  TariffsCubit(this._repository, this._categories)
    : super(const TariffsInitial());

  final TariffRepository _repository;
  final CategoryRepository _categories;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  Future<void> load() async {
    final token = ++_listToken;
    emit(const TariffsLoading());
    final categories = _loadCategories();
    try {
      final tariffs = await _repository.list();
      final loadedCategories = await categories;
      if (token != _listToken) {
        return;
      }
      emit(
        TariffsLoaded(
          tariffs: tariffs,
          categories: loadedCategories,
          categoryNames: {
            for (final category in loadedCategories)
              if (category.id != null) category.id!: category.name,
          },
        ),
      );
    } on Failure catch (failure) {
      categories.ignore();
      if (token == _listToken) {
        emit(TariffsFailure.of(failure));
      }
    }
  }

  Future<void> create(CreateTariffCommand command) =>
      _submit(() => _repository.create(command), (loaded, _) => loaded);

  Future<void> update(UpdateTariffCommand command) => _submit(
    () => _repository.update(command),
    (loaded, updated) => loaded.copyWith(
      tariffs: [
        for (final tariff in loaded.tariffs)
          tariff.id == updated.id ? updated : tariff,
      ],
    ),
  );

  Future<void> delete(int id) => _submit(
    () async {
      await _repository.delete(id);
      return id;
    },
    (loaded, id) => loaded.copyWith(
      tariffs: [
        for (final tariff in loaded.tariffs)
          if (tariff.id != id) tariff,
      ],
    ),
  );

  /// Keeps the list on screen while [write] runs and reports the outcome as
  /// soon as it is committed ([apply] reflects its answer). The refresh is
  /// best effort: its failure never turns a saved change into an error.
  Future<void> _submit<T extends Object>(
    Future<T> Function() write,
    TariffsLoaded Function(TariffsLoaded loaded, T result) apply,
  ) async {
    final current = state;
    if (current is! TariffsLoaded) {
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
      final tariffs = await _repository.list();
      final latest = state;
      if (token == _listToken && latest is TariffsLoaded) {
        emit(latest.copyWith(tariffs: tariffs));
      }
    } on Failure {
      // Keep the list on screen; the next load refreshes it.
    }
  }

  /// Best-effort: without categories rows fall back to `Category <id>`.
  Future<List<Category>> _loadCategories() async {
    try {
      return await _categories.list();
    } on Failure {
      return const [];
    }
  }
}
