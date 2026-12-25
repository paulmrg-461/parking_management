import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/core/sync/write_attempt.dart';
import 'package:parking_management/features/check_in/application/check_in_cubit.dart';
import 'package:parking_management/features/check_in/application/create_check_in.dart';
import 'package:parking_management/features/check_in/domain/entities/new_vehicle_info.dart';
import 'package:parking_management/features/check_in/domain/entities/parking_session.dart';
import 'package:parking_management/features/check_in/domain/repositories/check_in_repository.dart';
import 'package:parking_management/features/check_in/domain/repositories/stored_check_ins.dart';

const _inside = ValidationFailure('inside', 'DuplicateOpenSessionError');
const _garbled = ValidationFailure('<html>');

final _stay = ParkingSession(
  id: 9,
  plate: 'ABC123',
  status: ParkingSessionStatus.open,
  entryTime: DateTime.utc(2026),
  photoCount: 1,
);

class _Repository implements CheckInRepository {
  final sent = <WriteAttempt>[];
  final answers = <Failure>[];

  @override
  Future<ParkingSession> createCheckIn({
    required WriteAttempt attempt,
    required String plate,
    required List<XFile> photos,
    NewVehicleInfo? newVehicle,
    bool leftKeys = false,
    int? spotId,
    XFile? video,
  }) async {
    sent.add(attempt);
    if (answers.isNotEmpty) throw answers.removeAt(0);
    return _stay;
  }

  @override
  Future<List<ParkingSession>> listOpenSessions() async => [_stay];
}

class _Stored implements StoredCheckIns {
  final asked = <({String plate, int? lotId, List<String> keys})>[];
  ParkingSession? answer = _stay;
  Object? error;
  Future<void>? gate;

  @override
  Future<ParkingSession?> find({
    required String plate,
    required int? lotId,
    required List<String> heldKeys,
  }) async {
    asked.add((plate: plate, lotId: lotId, keys: heldKeys));
    await gate;
    if (error case final error?) throw error;
    return answer;
  }
}

void main() {
  late _Repository repository;
  late _Stored stored;
  late CheckInCubit cubit;
  int? lot;

  setUp(() {
    lot = 1;
    repository = _Repository();
    stored = _Stored();
    cubit = CheckInCubit(
      CreateCheckIn(repository),
      repository,
      activeLot: () => lot,
      stored: stored,
    );
    addTearDown(cubit.close);
  });

  Future<void> submit({String plate = 'ABC123', bool leftKeys = false}) =>
      cubit.submitCheckIn(plate: plate, photos: const [], leftKeys: leftKeys);

  /// A garbled answer, then other data that the server refuses.
  Future<void> retryWithChanges() async {
    repository.answers.addAll([_garbled, _inside]);
    await submit();
    await submit(plate: ' abc 123', leftKeys: true);
  }

  String? refusal() =>
      (cubit.state.submission as SubmissionFailed).failure?.code;

  test('Success: tells what the first attempt stored', () async {
    await retryWithChanges();

    expect(cubit.state.alreadyStored, _stay);
    expect(cubit.state.sessions, [_stay]);
    expect(stored.asked.single.plate, 'ABC123');
    expect(stored.asked.single.keys, contains(repository.sent.first.clientRef));
    expect(repository.sent, hasLength(2), reason: 'nothing is sent again');
  });

  test('Success: once told, it is not told again', () async {
    await retryWithChanges();
    stored.answer = null;
    repository.answers.add(_inside);

    await submit(leftKeys: true);

    expect(cubit.state.alreadyStored, isNull);
    expect(stored.asked.last.keys, isEmpty);
  });

  test('Success: a registered visit ends its earlier attempts', () async {
    repository.answers.add(_garbled);
    await submit();
    await submit(leftKeys: true);
    repository.answers.add(_inside);

    await submit(leftKeys: true);

    expect(
      stored.asked.single.keys,
      isNot(contains(repository.sent.first.clientRef)),
    );
  });

  test("Failure: another booth's entry keeps the usual message", () async {
    stored.answer = null;

    await retryWithChanges();

    expect(refusal(), 'DuplicateOpenSessionError');
    expect(cubit.state.alreadyStored, isNull);
  });

  test('Failure: a server without the function keeps it too', () async {
    stored.error = const ValidationFailure('no function');

    await retryWithChanges();

    expect(refusal(), 'DuplicateOpenSessionError');
    expect(cubit.state.alreadyStored, isNull);
  });

  test('Failure: other refusals ask nothing', () async {
    repository.answers.addAll([
      _garbled,
      const ValidationFailure('full', 'ParkingFullError'),
    ]);
    await submit();
    await submit(leftKeys: true);

    expect(stored.asked, isEmpty);
  });

  test(
    'Security: a held attempt of another lot or plate is not used',
    () async {
      repository.answers.addAll([_garbled, _garbled, _inside]);
      await submit();
      await submit(plate: 'XYZ789');
      lot = 2;
      await submit(leftKeys: true);

      final asked = stored.asked.single;
      expect(asked.lotId, 2);
      expect(asked.keys, isEmpty);
    },
  );
}
