import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../domain/entities/audit_entry.dart';
import '../domain/repositories/audit_repository.dart';

sealed class AuditState extends Equatable {
  const AuditState();

  @override
  List<Object?> get props => const [];
}

final class AuditInitial extends AuditState {
  const AuditInitial();
}

final class AuditLoading extends AuditState {
  const AuditLoading();
}

final class AuditLoaded extends AuditState {
  const AuditLoaded(
    this.entries, {
    this.from,
    this.to,
    this.table,
    this.actor,
    this.search,
  });

  final List<AuditEntry> entries;
  final DateTime? from;
  final DateTime? to;
  final String? table;
  final String? actor;
  final String? search;

  AuditLoaded withEntries(List<AuditEntry> entries) => AuditLoaded(
    entries,
    from: from,
    to: to,
    table: table,
    actor: actor,
    search: search,
  );

  /// Distinct actors in the current page, for the filter dropdown.
  List<String> get actors {
    final names = {
      for (final entry in entries)
        if (entry.actor != null && entry.actor!.isNotEmpty) entry.actor!,
    }.toList()..sort();
    return names;
  }

  @override
  List<Object?> get props => [entries, from, to, table, actor, search];
}

final class AuditFailure extends AuditState {
  const AuditFailure(this.message, {this.failure});

  AuditFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

class AuditCubit extends ResilientCubit<AuditState> {
  AuditCubit(this._repository) : super(const AuditInitial());

  final AuditRepository _repository;

  /// Filters asked last; they reach the state with their answer.
  AuditLoaded _filters = const AuditLoaded([]);

  /// Latest request: older answers are dropped.
  int _token = 0;

  Future<void> load({
    DateTime? from,
    DateTime? to,
    String? table,
    String? actor,
    String? search,
    bool clearFilters = false,
  }) async {
    final previous = _filters;
    final filters = AuditLoaded(
      const [],
      from: clearFilters ? null : (from ?? previous.from),
      to: clearFilters ? null : (to ?? previous.to),
      table: clearFilters ? null : (table ?? previous.table),
      actor: clearFilters ? null : (actor ?? previous.actor),
      search: clearFilters ? null : (search ?? previous.search),
    );
    _filters = filters;
    await _read(filters);
  }

  Future<void> _read(AuditLoaded filters) async {
    final token = ++_token;
    emit(const AuditLoading());
    try {
      final entries = await _repository.list(
        from: filters.from,
        to: filters.to,
        table: filters.table,
        actor: filters.actor,
        search: filters.search,
      );
      if (token == _token) {
        emit(filters.withEntries(entries));
      }
    } on Failure catch (failure) {
      if (token == _token) {
        emit(AuditFailure.of(failure));
      }
    }
  }
}
