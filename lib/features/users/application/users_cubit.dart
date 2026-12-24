import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../auth/domain/entities/user.dart';
import '../domain/commands/create_user_command.dart';
import '../domain/commands/update_user_command.dart';
import '../domain/repositories/user_repository.dart';
import '../../../core/state/resilient_cubit.dart';

sealed class UsersState extends Equatable {
  const UsersState();

  @override
  List<Object?> get props => const [];
}

final class UsersInitial extends UsersState {
  const UsersInitial();
}

final class UsersLoading extends UsersState {
  const UsersLoading();
}

final class UsersLoaded extends UsersState {
  const UsersLoaded(this.users, {this.submission = const SubmissionIdle()});

  final List<User> users;
  final Submission submission;

  UsersLoaded copyWith({List<User>? users, Submission? submission}) =>
      UsersLoaded(
        users ?? this.users,
        submission: submission ?? this.submission,
      );

  UsersLoaded withUser(User updated) => copyWith(
    users: [for (final user in users) user.id == updated.id ? updated : user],
  );

  @override
  List<Object?> get props => [users, submission];
}

/// The list itself could not be loaded (action errors never land here).
final class UsersFailure extends UsersState {
  const UsersFailure(this.message, {this.failure});

  UsersFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

class UsersCubit extends ResilientCubit<UsersState>
    with SingleFlight<UsersState> {
  UsersCubit(this._repository) : super(const UsersInitial());

  final UserRepository _repository;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  Future<void> load() async {
    final token = ++_listToken;
    emit(const UsersLoading());
    try {
      final users = await _repository.list();
      if (token == _listToken) {
        emit(UsersLoaded(users));
      }
    } on Failure catch (failure) {
      if (token == _listToken) {
        emit(UsersFailure.of(failure));
      }
    }
  }

  Future<void> create(CreateUserCommand command) =>
      _submit(() => _repository.create(command), (loaded, _) => loaded);

  Future<void> resetPin(User user, String pin) async {
    final id = user.id;
    if (id != null) {
      await _submit(() => _repository.resetPin(id, pin), (loaded, _) => loaded);
    }
  }

  Future<void> delete(User user) async {
    final id = user.id;
    if (id == null) {
      return;
    }
    await _submit(
      () async {
        await _repository.delete(id);
        return id;
      },
      (loaded, id) => loaded.copyWith(
        users: [
          for (final item in loaded.users)
            if (item.id != id) item,
        ],
      ),
    );
  }

  Future<void> toggleActive(User user) async {
    final id = user.id;
    if (id == null) {
      return;
    }
    await _submit(
      () => _repository.update(
        UpdateUserCommand(id: id, isActive: !user.isActive),
      ),
      (loaded, updated) => loaded.withUser(updated),
    );
  }

  /// Keeps the list on screen while [write] runs and reports the outcome as
  /// soon as it is committed ([apply] reflects its answer). The refresh is
  /// best effort: its failure never turns a saved change into an error.
  Future<void> _submit<T extends Object>(
    Future<T> Function() write,
    UsersLoaded Function(UsersLoaded loaded, T result) apply,
  ) async {
    final current = state;
    if (current is! UsersLoaded) {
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
      final users = await _repository.list();
      final latest = state;
      if (token == _listToken && latest is UsersLoaded) {
        emit(latest.copyWith(users: users));
      }
    } on Failure {
      // Keep the list on screen; the next load refreshes it.
    }
  }
}
