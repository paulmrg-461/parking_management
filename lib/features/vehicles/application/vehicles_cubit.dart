import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/pagination/paged_result.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../categories/domain/entities/category.dart';
import '../../categories/domain/repositories/category_repository.dart';
import '../domain/commands/create_vehicle_command.dart';
import '../domain/commands/update_vehicle_command.dart';
import '../domain/entities/vehicle.dart';
import '../domain/repositories/vehicle_repository.dart';
import '../../../core/state/resilient_cubit.dart';

/// What the last successful write did, so the page can confirm it correctly.
enum VehiclesAction { created, updated }

sealed class VehiclesState extends Equatable {
  const VehiclesState();

  @override
  List<Object?> get props => const [];
}

final class VehiclesInitial extends VehiclesState {
  const VehiclesInitial();
}

final class VehiclesLoading extends VehiclesState {
  const VehiclesLoading();
}

/// Loaded page(s) of vehicles plus the categories for the create form and a
/// precomputed categoryId → name map (O(1) per row).
final class VehiclesLoaded extends VehiclesState {
  const VehiclesLoaded({
    required this.vehicles,
    this.categories = const [],
    this.categoryNames = const {},
    this.total,
    this.loadingMore = false,
    this.submission = const SubmissionIdle(),
    this.query = '',
    this.lastAction,
  });

  final List<Vehicle> vehicles;
  final List<Category> categories;
  final Map<int, String> categoryNames;
  final int? total;
  final bool loadingMore;
  final Submission submission;

  /// Active plate search (`''` = no filter).
  final String query;

  /// Last successful create/update, cleared by the next load.
  final VehiclesAction? lastAction;

  bool get hasMore => total != null && total! > vehicles.length;

  String categoryNameOf(Vehicle vehicle) =>
      categoryNames[vehicle.categoryId] ?? 'Category ${vehicle.categoryId}';

  VehiclesLoaded copyWith({
    List<Vehicle>? vehicles,
    int? total,
    bool? loadingMore,
    Submission? submission,
    String? query,
    VehiclesAction? lastAction,
  }) => VehiclesLoaded(
    vehicles: vehicles ?? this.vehicles,
    categories: categories,
    categoryNames: categoryNames,
    total: total ?? this.total,
    loadingMore: loadingMore ?? this.loadingMore,
    submission: submission ?? this.submission,
    query: query ?? this.query,
    lastAction: lastAction ?? this.lastAction,
  );

  /// The list after vehicle [id] was deleted.
  VehiclesLoaded without(int id) {
    final rows = [
      for (final vehicle in vehicles)
        if (vehicle.id != id) vehicle,
    ];
    final removed = vehicles.length - rows.length;
    return copyWith(
      vehicles: rows,
      total: total == null ? null : total! - removed,
      loadingMore: false,
    );
  }

  @override
  List<Object?> get props => [
    vehicles,
    categories,
    categoryNames,
    total,
    loadingMore,
    submission,
    query,
    lastAction,
  ];
}

/// The list itself could not be loaded (action errors never land here).
final class VehiclesFailure extends VehiclesState {
  const VehiclesFailure(this.message, {this.failure});

  VehiclesFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

class VehiclesCubit extends ResilientCubit<VehiclesState>
    with SingleFlight<VehiclesState> {
  VehiclesCubit(
    this._repository,
    this._categories, {
    this.pageSize = defaultPageSize,
    this.searchDebounce = const Duration(milliseconds: 300),
  }) : super(const VehiclesInitial());

  final VehicleRepository _repository;
  final CategoryRepository _categories;
  final int pageSize;
  final Duration searchDebounce;

  Timer? _searchTimer;

  /// Latest first-page request: older answers are dropped.
  int _searchToken = 0;

  /// Search last asked for; the state follows when its page arrives.
  String _query = '';

  Future<void> load() => _loadPage(_query);

  /// Debounced plate search; the list reloads from the server on each term.
  void search(String raw) {
    _searchTimer?.cancel();
    _searchTimer = Timer(searchDebounce, () => _loadPage(raw.trim()));
  }

  Future<void> _loadPage(String query) async {
    final token = ++_searchToken;
    _query = query;
    emit(const VehiclesLoading());
    final categories = _loadCategories();
    try {
      final page = await _page(0, query);
      final loadedCategories = await categories;
      if (token != _searchToken) {
        return;
      }
      emit(_loaded(page, loadedCategories, query: query));
    } on Failure catch (failure) {
      categories.ignore();
      if (token != _searchToken) {
        return;
      }
      emit(VehiclesFailure.of(failure));
    }
  }

  /// The page is only appended to the list it was asked for: a search or a
  /// refresh that landed meanwhile makes it useless.
  Future<void> loadMore() async {
    final current = state;
    if (current is! VehiclesLoaded || !current.hasMore || current.loadingMore) {
      return;
    }
    emit(current.copyWith(loadingMore: true));
    final vehicles = current.vehicles;
    try {
      final page = await _page(vehicles.length, current.query);
      final latest = state;
      if (latest is VehiclesLoaded && identical(latest.vehicles, vehicles)) {
        emit(
          latest.copyWith(
            vehicles: [...vehicles, ...page.items],
            total: page.total,
            loadingMore: false,
          ),
        );
      }
    } on Failure catch (failure) {
      final latest = state;
      if (latest is VehiclesLoaded && identical(latest.vehicles, vehicles)) {
        emit(
          latest.copyWith(
            loadingMore: false,
            // While a write runs the submission belongs to it.
            submission: isWriting ? null : SubmissionFailed.of(failure),
          ),
        );
      }
    }
  }

  Future<void> create(CreateVehicleCommand command) => _submit(
    () => _repository.create(command),
    action: VehiclesAction.created,
    apply: (loaded, _) => loaded,
  );

  Future<void> update(UpdateVehicleCommand command) => _submit(
    () => _repository.update(command),
    action: VehiclesAction.updated,
    apply: (loaded, updated) => loaded.copyWith(
      vehicles: [
        for (final vehicle in loaded.vehicles)
          vehicle.id == updated.id ? updated : vehicle,
      ],
    ),
  );

  Future<void> delete(int id) => _submit(() async {
    await _repository.delete(id);
    return id;
  }, apply: (loaded, id) => loaded.without(id));

  /// Keeps the list on screen while [write] runs and reports the outcome as
  /// soon as it is committed ([apply] reflects its answer). The refresh is
  /// best effort: its failure never turns a saved change into an error.
  Future<void> _submit<T extends Object>(
    Future<T> Function() write, {
    required VehiclesLoaded Function(VehiclesLoaded loaded, T result) apply,
    VehiclesAction? action,
  }) async {
    final current = state;
    if (current is! VehiclesLoaded) {
      return;
    }
    final committed = await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final result = await write();
        emit(
          apply(latestOr(current), result).copyWith(
            submission: action == null
                ? const SubmissionIdle()
                : SubmissionSucceeded<Object?>(result),
            lastAction: action,
          ),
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
    final token = ++_searchToken;
    final query = _query;
    try {
      final page = await _page(0, query);
      final latest = state;
      if (token == _searchToken && latest is VehiclesLoaded) {
        emit(
          latest.copyWith(
            vehicles: page.items,
            total: page.total,
            query: query,
            loadingMore: false,
          ),
        );
      }
    } on Failure {
      // Keep the list on screen; the next load refreshes it.
    }
  }

  Future<PagedResult<Vehicle>> _page(int offset, String query) =>
      _repository.listPage(
        offset: offset,
        limit: pageSize,
        query: query.isEmpty ? null : query,
      );

  /// Best-effort: without categories rows fall back to `Category <id>`.
  Future<List<Category>> _loadCategories() async {
    try {
      return await _categories.list();
    } on Failure {
      return const [];
    }
  }

  VehiclesLoaded _loaded(
    PagedResult<Vehicle> page,
    List<Category> categories, {
    String query = '',
  }) => VehiclesLoaded(
    vehicles: page.items,
    categories: categories,
    categoryNames: {
      for (final category in categories)
        if (category.id != null) category.id!: category.name,
    },
    total: page.total,
    query: query,
  );

  @override
  Future<void> close() {
    _searchTimer?.cancel();
    return super.close();
  }
}
