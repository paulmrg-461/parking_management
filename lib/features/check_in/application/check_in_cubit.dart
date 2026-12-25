import 'package:cross_file/cross_file.dart';
import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/attempt_key.dart';
import '../../../core/sync/client_ref.dart';
import '../../../core/sync/write_attempt.dart';
import '../domain/check_in_retry.dart';
import '../domain/entities/new_vehicle_info.dart';
import '../domain/entities/parking_session.dart';
import '../domain/repositories/check_in_repository.dart';
import '../domain/repositories/stored_check_ins.dart';
import 'check_in_attempt.dart';
import 'create_check_in.dart';
import '../../../core/state/resilient_cubit.dart';

enum SessionsStatus { loading, loaded, failure }

/// Open-sessions list and the check-in [submission] are orthogonal: the form
/// works (and queues offline) even when the list failed to load, and a
/// failed submit never hides the list.
class CheckInState extends Equatable {
  const CheckInState({
    this.status = SessionsStatus.loading,
    this.sessions = const [],
    this.loadError,
    this.loadFailure,
    this.submission = const SubmissionIdle(),
    this.alreadyStored,
  });

  final SessionsStatus status;
  final List<ParkingSession> sessions;
  final String? loadError;
  final Failure? loadFailure;
  final Submission submission;

  /// The stay an earlier attempt registered, when it is why [submission] was
  /// refused: what the operator changed since then was not saved.
  final ParkingSession? alreadyStored;

  CheckInState copyWith({
    SessionsStatus? status,
    List<ParkingSession>? sessions,
    String? loadError,
    Failure? loadFailure,
    Submission? submission,
    ParkingSession? alreadyStored,
  }) => CheckInState(
    status: status ?? this.status,
    sessions: sessions ?? this.sessions,
    loadError: loadError,
    loadFailure: loadFailure,
    submission: submission ?? this.submission,
    alreadyStored: alreadyStored,
  );

  @override
  List<Object?> get props => [
    status,
    sessions,
    loadError,
    loadFailure?.code,
    submission,
    alreadyStored,
  ];
}

/// The plate at the desk and the lot it enters.
typedef _Visit = ({String plate, int? lotId});

class CheckInCubit extends ResilientCubit<CheckInState> {
  CheckInCubit(
    this._createCheckIn,
    this._repository, {
    required this._activeLot,
    this._stored,
    String Function() newKey = newClientRef,
    DateTime Function() clock = DateTime.now,
  }) : _keys = AttemptKeys(
         newKey: newKey,
         maxAge: checkInRetryWindow,
         clock: clock,
       ),
       super(const CheckInState());

  final CreateCheckIn _createCheckIn;
  final CheckInRepository _repository;
  final int? Function() _activeLot;
  final StoredCheckIns? _stored;

  /// Idempotency keys of the check-ins without a known outcome. The same plate
  /// can come back later, so unlike a charge the key must not outlive its
  /// visit: a created or queued session (the outbox entry then holds it), a
  /// typed rejection or the retry window end it.
  final AttemptKeys _keys;

  Future<void> loadOpenSessions() async {
    emit(state.copyWith(status: SessionsStatus.loading));
    try {
      final sessions = await _repository.listOpenSessions();
      emit(state.copyWith(status: SessionsStatus.loaded, sessions: sessions));
    } on Failure catch (failure) {
      emit(
        state.copyWith(
          status: SessionsStatus.failure,
          loadError: failure.message,
          loadFailure: failure,
        ),
      );
    }
  }

  /// Submits a check-in; validation happens in [CreateCheckIn]. [newVehicle]
  /// is only passed when the plate is not yet registered.
  Future<void> submitCheckIn({
    required String plate,
    required List<XFile> photos,
    NewVehicleInfo? newVehicle,
    bool leftKeys = false,
    int? spotId,
    XFile? video,
  }) async {
    if (state.submission.isInProgress) return;
    emit(state.copyWith(submission: const SubmissionInProgress()));
    final lotId = _activeLot();
    final attempt = checkInAttemptOf(
      lotId: lotId,
      plate: plate,
      photos: photos,
      newVehicle: newVehicle,
      leftKeys: leftKeys,
      spotId: spotId,
      video: video,
    );
    final visit = (plate: normalizePlateText(plate), lotId: lotId);
    try {
      final session = await _createCheckIn(
        attempt: WriteAttempt(
          clientRef: _keys.keyFor(attempt, about: '$visit'),
          lotId: lotId,
        ),
        plate: plate,
        photos: photos,
        newVehicle: newVehicle,
        leftKeys: leftKeys,
        spotId: spotId,
        video: video,
      );
      _keys.releaseAbout('$visit');
      emit(
        state.copyWith(
          status: SessionsStatus.loaded,
          sessions: await _sessionsAfter(session),
          submission: SubmissionSucceeded<ParkingSession>(session),
        ),
      );
    } on Failure catch (failure) {
      if (_isRejection(failure)) {
        _keys.release(attempt);
      }
      await _refused(failure, visit);
    } catch (error, stackTrace) {
      reportUnexpected(error, stackTrace);
      // A non-Failure throw (unreadable photo, Hive write error) used to leave
      // the form spinning forever with no state change.
      emit(
        state.copyWith(
          submission: SubmissionFailed.of(
            const ValidationFailure('', ClientFailureCodes.unexpected),
          ),
        ),
      );
    }
  }

  /// "Already inside" may be this desk's own entry, whose answer was lost.
  Future<void> _refused(Failure failure, _Visit visit) async {
    final stored = failure.code == _alreadyInside
        ? await _storedEntry(visit)
        : null;
    if (stored == null) {
      emit(state.copyWith(submission: SubmissionFailed.of(failure)));
      return;
    }
    _keys.releaseAbout('$visit');
    emit(
      state.copyWith(
        status: SessionsStatus.loaded,
        sessions: await _sessionsAfter(stored),
        submission: SubmissionFailed.of(failure),
        alreadyStored: stored,
      ),
    );
  }

  /// Best effort: without an answer the operator gets the usual message.
  Future<ParkingSession?> _storedEntry(_Visit visit) async {
    try {
      return await _stored
          ?.find(
            plate: visit.plate,
            lotId: visit.lotId,
            heldKeys: _keys.keysAbout('$visit'),
          )
          .timeout(_lookupPatience);
    } on Object {
      return null;
    }
  }

  static const _alreadyInside = 'DuplicateOpenSessionError';
  static const _lookupPatience = Duration(seconds: 5);

  /// The server (or a local rule) refused it with a typed code, so nothing was
  /// saved under the key. Without a code it may be a gateway answer to a
  /// check-in that did commit.
  static bool _isRejection(Failure failure) =>
      failure is ValidationFailure && failure.code != null;

  /// Fresh list from the server. The car is already registered (or queued), so
  /// a refresh that fails for any reason only prepends the new session to what
  /// is on screen.
  Future<List<ParkingSession>> _sessionsAfter(ParkingSession created) async {
    try {
      return await _repository.listOpenSessions();
    } catch (error, stackTrace) {
      reportUnexpected(error, stackTrace);
      return [created, ...state.sessions.where((s) => s.id != created.id)];
    }
  }
}
