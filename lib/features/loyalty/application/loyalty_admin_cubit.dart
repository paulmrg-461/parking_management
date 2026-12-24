import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/loyalty_account.dart';
import '../domain/entities/loyalty_report.dart';
import '../domain/entities/loyalty_settings.dart';
import '../domain/repositories/loyalty_repository.dart';

sealed class LoyaltyAdminState extends Equatable {
  const LoyaltyAdminState();

  @override
  List<Object?> get props => const [];
}

final class LoyaltyAdminInitial extends LoyaltyAdminState {
  const LoyaltyAdminInitial();
}

final class LoyaltyAdminLoading extends LoyaltyAdminState {
  const LoyaltyAdminLoading();
}

final class LoyaltyAdminLoaded extends LoyaltyAdminState {
  const LoyaltyAdminLoaded(
    this.settings,
    this.accounts, {
    this.report,
    this.submission = const SubmissionIdle(),
  });

  final LoyaltySettings settings;
  final List<LoyaltyAccount> accounts;
  final LoyaltyReport? report;
  final Submission submission;

  LoyaltyAdminLoaded copyWith({
    LoyaltySettings? settings,
    List<LoyaltyAccount>? accounts,
    LoyaltyReport? report,
    Submission? submission,
  }) => LoyaltyAdminLoaded(
    settings ?? this.settings,
    accounts ?? this.accounts,
    report: report ?? this.report,
    submission: submission ?? this.submission,
  );

  @override
  List<Object?> get props => [settings, accounts, report, submission];
}

final class LoyaltyAdminFailure extends LoyaltyAdminState {
  const LoyaltyAdminFailure(this.message, {this.failure});

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

/// Admin screen: program settings, members and the impact report.
class LoyaltyAdminCubit extends ResilientCubit<LoyaltyAdminState>
    with SingleFlight<LoyaltyAdminState> {
  LoyaltyAdminCubit(this._repository) : super(const LoyaltyAdminInitial());

  final LoyaltyRepository _repository;
  String? _search;

  /// Latest accounts/report requests: older answers are dropped.
  int _accountsToken = 0;
  int _reportToken = 0;

  Future<void> load() async {
    final token = ++_accountsToken;
    emit(const LoyaltyAdminLoading());
    try {
      final settings = await _repository.loadSettings();
      final accounts = await _repository.accounts(search: _search);
      if (token == _accountsToken) {
        emit(LoyaltyAdminLoaded(settings, accounts));
      }
    } on Failure catch (failure) {
      if (token == _accountsToken) {
        emit(LoyaltyAdminFailure(failure.message, failure: failure));
      }
    }
  }

  Future<void> save(LoyaltySettings settings) => _submit(
    () => _repository.saveSettings(settings),
    (loaded, saved) => loaded.copyWith(settings: saved),
  );

  Future<void> search(String value) async {
    if (state is! LoyaltyAdminLoaded) {
      return;
    }
    _search = value.trim().isEmpty ? null : value.trim();
    await _readAccounts(onFailure: _reportReadFailure);
  }

  /// The adjustment is reported as soon as it is committed: a failed refresh
  /// must not invite the admin to add the points again.
  Future<void> adjust({
    required String plate,
    required int delta,
    required String reason,
  }) async {
    final committed = await _submit(
      () => _repository.adjust(plate: plate, delta: delta, reason: reason),
      (loaded, result) => loaded.copyWith(
        accounts: [
          for (final account in loaded.accounts)
            account.plate == result.plate
                ? account.withProgress(result.progress)
                : account,
        ],
      ),
    );
    if (committed) {
      await _readAccounts();
    }
  }

  Future<void> loadReport(DateTime start, DateTime end) async {
    if (state is! LoyaltyAdminLoaded) {
      return;
    }
    final token = ++_reportToken;
    try {
      final report = await _repository.report(start: start, end: end);
      final latest = state;
      if (token == _reportToken && latest is LoyaltyAdminLoaded) {
        emit(latest.copyWith(report: report));
      }
    } on Failure catch (failure) {
      if (token == _reportToken) {
        _reportReadFailure(failure);
      }
    }
  }

  /// Answers whether [write] was committed; [apply] reflects its answer.
  Future<bool> _submit<T extends Object>(
    Future<T> Function() write,
    LoyaltyAdminLoaded Function(LoyaltyAdminLoaded loaded, T result) apply,
  ) async {
    final current = state;
    if (current is! LoyaltyAdminLoaded) {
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

  /// Accounts of the current search. Without [onFailure] it is best effort
  /// and keeps the rows on screen.
  Future<void> _readAccounts({void Function(Failure)? onFailure}) async {
    final token = ++_accountsToken;
    try {
      final accounts = await _repository.accounts(search: _search);
      final latest = state;
      if (token == _accountsToken && latest is LoyaltyAdminLoaded) {
        emit(latest.copyWith(accounts: accounts));
      }
    } on Failure catch (failure) {
      if (token == _accountsToken) {
        onFailure?.call(failure);
      }
    }
  }

  /// While a write runs the submission belongs to it: a failed read must not
  /// look like its outcome.
  void _reportReadFailure(Failure failure) {
    final latest = state;
    if (latest is LoyaltyAdminLoaded && !isWriting) {
      emit(latest.copyWith(submission: SubmissionFailed.of(failure)));
    }
  }
}
