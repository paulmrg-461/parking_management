import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/merchant.dart';
import '../domain/repositories/merchant_repository.dart';

sealed class MerchantsState extends Equatable {
  const MerchantsState();

  @override
  List<Object?> get props => const [];
}

final class MerchantsInitial extends MerchantsState {
  const MerchantsInitial();
}

final class MerchantsLoading extends MerchantsState {
  const MerchantsLoading();
}

final class MerchantsLoaded extends MerchantsState {
  const MerchantsLoaded(
    this.merchants,
    this.maxPerSession, {
    this.submission = const SubmissionIdle(),
    this.justCreated,
  });

  final List<Merchant> merchants;
  final int maxPerSession;
  final Submission submission;

  /// Credentials returned exactly once by a create or a reset.
  final MerchantCredentials? justCreated;

  MerchantsLoaded copyWith({
    List<Merchant>? merchants,
    int? maxPerSession,
    Submission? submission,
    MerchantCredentials? justCreated,
    bool clearCredentials = false,
  }) => MerchantsLoaded(
    merchants ?? this.merchants,
    maxPerSession ?? this.maxPerSession,
    submission: submission ?? this.submission,
    justCreated: clearCredentials ? null : (justCreated ?? this.justCreated),
  );

  MerchantsLoaded withMerchant(Merchant saved) => copyWith(
    merchants: [
      for (final merchant in merchants)
        merchant.id == saved.id ? saved : merchant,
      if (merchants.every((merchant) => merchant.id != saved.id)) saved,
    ],
  );

  @override
  List<Object?> get props => [
    merchants,
    maxPerSession,
    submission,
    justCreated,
  ];
}

final class MerchantsFailure extends MerchantsState {
  const MerchantsFailure(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure.message, failure.code];
}

/// Admin list: CRUD, credentials, the per-vehicle policy and the desk helpers.
class MerchantsCubit extends ResilientCubit<MerchantsState>
    with SingleFlight<MerchantsState> {
  MerchantsCubit(this._repository) : super(const MerchantsInitial());

  final MerchantRepository _repository;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  Future<void> load() async {
    final token = ++_listToken;
    emit(const MerchantsLoading());
    try {
      final results = await Future.wait<Object>([
        _repository.list(),
        _repository.loadPolicy(),
      ]);
      if (token != _listToken) {
        return;
      }
      emit(MerchantsLoaded(results[0] as List<Merchant>, results[1] as int));
    } on Failure catch (failure) {
      if (token == _listToken) {
        emit(MerchantsFailure(failure));
      }
    }
  }

  Future<void> save(MerchantDraft draft) async {
    final committed = await _submit(() async {
      final result = await _repository.save(draft);
      return (MerchantsLoaded loaded) => loaded
          .withMerchant(result.merchant)
          .copyWith(
            submission: SubmissionSucceeded<Merchant>(result.merchant),
            justCreated: result.credentials,
          );
    });
    if (committed) {
      await _refresh();
    }
  }

  Future<void> resetCredentials(
    int merchantId, {
    bool rotateToken = false,
  }) async {
    final committed = await _submit(() async {
      final credentials = await _repository.resetCredentials(
        merchantId,
        rotateToken: rotateToken,
      );
      return (MerchantsLoaded loaded) => loaded.copyWith(
        submission: SubmissionSucceeded<MerchantCredentials>(credentials),
        justCreated: credentials,
      );
    });
    if (committed) {
      await _refresh();
    }
  }

  Future<void> delete(int merchantId) async {
    final committed = await _submit(() async {
      await _repository.delete(merchantId);
      return (MerchantsLoaded loaded) => loaded.copyWith(
        merchants: [
          for (final merchant in loaded.merchants)
            if (merchant.id != merchantId) merchant,
        ],
        submission: const SubmissionSucceeded<Object?>(null),
      );
    });
    if (committed) {
      await _refresh();
    }
  }

  Future<void> savePolicy(int maxPerSession) => _submit(() async {
    final value = await _repository.savePolicy(maxPerSession);
    return (MerchantsLoaded loaded) => loaded.copyWith(
      maxPerSession: value,
      submission: SubmissionSucceeded<int>(value),
    );
  });

  /// Runs one write at a time; it answers how to reflect itself on the state
  /// that is on screen by then. Answers whether it was committed.
  Future<bool> _submit(
    Future<MerchantsLoaded Function(MerchantsLoaded loaded)> Function() write,
  ) async {
    final current = state;
    if (current is! MerchantsLoaded) {
      return false;
    }
    final committed = await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final apply = await write();
        emit(apply(latestOr(current)));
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

  void dismissCredentials() {
    final current = state;
    if (current is MerchantsLoaded) {
      emit(current.copyWith(clearCredentials: true));
    }
  }

  Future<void> _refresh() async {
    final token = ++_listToken;
    try {
      final merchants = await _repository.list();
      final latest = state;
      if (token == _listToken && latest is MerchantsLoaded) {
        emit(latest.copyWith(merchants: merchants));
      }
    } on Failure {
      // Keep the list already on screen.
    }
  }
}
