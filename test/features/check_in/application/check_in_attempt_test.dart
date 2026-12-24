import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/pending_photo_storage.dart';
import 'package:parking_management/features/check_in/application/check_in_cubit.dart';
import 'package:parking_management/features/check_in/application/create_check_in.dart';
import 'package:parking_management/features/check_in/domain/entities/new_vehicle_info.dart';
import 'package:parking_management/features/check_in/domain/entities/parking_session.dart';
import 'package:parking_management/features/check_in/infrastructure/check_in_remote_data_source.dart';
import 'package:parking_management/features/check_in/infrastructure/check_in_repository_impl.dart';

import '../../../helpers/fake_sync_outbox.dart';
import '../../../helpers/gate.dart';

/// Opens one session per plate and answers a known key with its first
/// session, like `check_in`. [lostAnswer] fails a call AFTER the commit.
class _Server extends Fake implements CheckInRemoteDataSource {
  final sessions = <String, ParkingSession>{};
  final inside = <String>{};
  final keys = <String>[];
  final gate = Gate();
  Failure? lostAnswer;

  @override
  Future<List<ParkingSession>> listOpenSessions() async => const [];

  @override
  Future<ParkingSession> createCheckIn({
    required String plate,
    required List<XFile> photos,
    NewVehicleInfo? newVehicle,
    bool leftKeys = false,
    int? spotId,
    XFile? video,
    String? idempotencyKey,
    DateTime? clientEntryTime,
    int? lotId,
  }) async {
    keys.add(idempotencyKey!);
    await gate.pass();
    final session = _commit(plate, idempotencyKey);
    final lost = lostAnswer;
    if (lost != null) throw lost;
    return session;
  }

  ParkingSession _commit(String plate, String key) {
    final replay = sessions[key];
    if (replay != null) return replay;
    if (!inside.add(plate)) {
      throw const ValidationFailure('inside', 'DuplicateOpenSessionError');
    }
    return sessions[key] = ParkingSession(
      id: sessions.length + 1,
      plate: plate,
      status: ParkingSessionStatus.open,
      entryTime: DateTime.utc(2026),
      photoCount: 0,
    );
  }
}

class _Outbox extends FakeSyncOutbox {
  bool full = false;

  @override
  Future<void> enqueue(PendingMutation mutation) async {
    if (full) throw StateError('disk full');
    await super.enqueue(mutation);
  }
}

class _Photos extends Fake implements PendingPhotoStorage {
  @override
  Future<List<String>> persist({
    required String clientRef,
    required List<XFile> photos,
  }) async => [for (var i = 0; i < photos.length; i++) '$clientRef/$i'];
}

XFile _photo(String path) => XFile.fromData(Uint8List(3), path: path);

void main() {
  late _Server server;
  late _Outbox outbox;
  late LotSession lots;
  late CheckInCubit cubit;
  late DateTime now;

  /// A new page: nothing held in memory survives it.
  CheckInCubit openPage() {
    final repository = CheckInRepositoryImpl(server, outbox, _Photos());
    final page = CheckInCubit(
      CreateCheckIn(repository),
      repository,
      activeLot: () => lots.activeLotId,
      clock: () => now,
    );
    addTearDown(page.close);
    return page;
  }

  setUp(() {
    server = _Server();
    outbox = _Outbox();
    lots = LotSession()..select(1);
    now = DateTime.utc(2026);
    cubit = openPage();
  });

  Future<void> submit(
    String plate, {
    List<XFile> photos = const [],
    int? spotId,
  }) => cubit.submitCheckIn(plate: plate, photos: photos, spotId: spotId);

  ParkingSession created() =>
      (cubit.state.submission as SubmissionSucceeded<ParkingSession>).result;

  /// The server opened the session, the answer was lost and the queue could
  /// not be written: the operator only sees an error.
  Future<void> loseAnswer(String plate, {List<XFile> photos = const []}) async {
    server.lostAnswer = const ServerFailure('gateway');
    outbox.full = true;
    await submit(plate, photos: photos);
    expect(cubit.state.submission, isA<SubmissionFailed>());
    server.lostAnswer = null;
    outbox.full = false;
  }

  group('an attempt with an unknown outcome', () {
    test('Success: the retry shows the original session', () async {
      final photo = _photo('/tmp/a.jpg');
      await loseAnswer('ABC123', photos: [photo]);

      await submit(' abc 123', photos: [photo]);

      expect(created().id, 1);
      expect(server.keys.toSet(), hasLength(1));
    });

    test('Success: another plate in between keeps it', () async {
      await loseAnswer('ABC123');
      await submit('XYZ999');

      await submit('ABC123');

      expect(created().id, 1);
    });

    test('Success: a retry that is queued carries the first key', () async {
      await loseAnswer('ABC123');
      server.lostAnswer = const NetworkFailure('offline');

      await submit('ABC123');

      final payload = outbox.enqueued.single.decodePayload();
      expect(payload['client_ref'], server.keys.first);
    });

    test('Security: another spot or photo gets another key', () async {
      await loseAnswer('ABC123');

      await submit('ABC123', spotId: 4);
      await submit('ABC123', photos: [_photo('/tmp/new.jpg')]);

      expect(server.keys.toSet(), hasLength(3));
    });

    test('Security: after the retry window it is a new visit', () async {
      await loseAnswer('ABC123');
      server.inside.clear();
      now = now.add(const Duration(minutes: 11));

      await submit('ABC123');

      expect(created().id, 2);
    });

    test('Security: a typed rejection ends the attempt', () async {
      server.inside.add('ABC123');
      await submit('ABC123');
      server.inside.clear();

      await submit('ABC123');

      expect(server.keys.toSet(), hasLength(2));
    });

    test('Security: the key does not follow the user to another lot', () async {
      await loseAnswer('ABC123');
      lots.select(2);

      await submit('ABC123');

      expect(server.keys.toSet(), hasLength(2));
    });
  });

  test(
    'Security: a finished check-in is not replayed as a new visit',
    () async {
      await submit('ABC123');
      server.inside.remove('ABC123');

      await submit('ABC123');

      expect(created().id, 2);
    },
  );

  group('a queued attempt', () {
    setUp(() => server.lostAnswer = const ServerFailure('gateway'));

    test('Success: a 5xx is queued with the key of the attempt', () async {
      await submit('ABC123');

      expect(created().status, ParkingSessionStatus.pendingSync);
      final payload = outbox.enqueued.single.decodePayload();
      expect(payload['client_ref'], server.keys.single);
    });

    test('Success: sent again from a new page, it is the same one', () async {
      await submit('ABC123');
      server.lostAnswer = null;
      cubit = openPage();

      await submit('ABC123');

      expect(created().id, 1);
      expect(server.keys.toSet(), hasLength(1));
    });

    test('Failure: still offline, it is not queued twice', () async {
      await submit('ABC123');
      await submit('ABC123');

      expect(outbox.enqueued, hasLength(1));
    });

    test('Security: new evidence is a new attempt, never dropped', () async {
      await submit('ABC123');
      server.lostAnswer = const NetworkFailure('offline');
      server.inside.clear();

      await submit('ABC123', photos: [_photo('/tmp/a.jpg')]);

      expect(outbox.enqueued, hasLength(2));
    });

    test('Security: the entry of another lot does not lend its key', () async {
      await submit('ABC123');
      server.inside.clear();
      lots.select(2);

      await submit('ABC123');

      expect(server.keys.toSet(), hasLength(2));
    });
  });

  test('Security: a lot switch during the request keeps the lot', () async {
    server.lostAnswer = const NetworkFailure('offline');
    server.gate.hold();
    final submitting = submit('ABC123');
    await Future<void>.delayed(Duration.zero);

    lots.select(2);
    server.gate.release();
    await submitting;

    expect(outbox.enqueued.single.decodePayload()['lot_id'], 1);
  });
}
