import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/check_in/domain/entities/parking_session.dart';
import 'package:parking_management/features/lpr/application/lpr_inbox_cubit.dart';
import 'package:parking_management/features/lpr/domain/commands/confirm_lpr_entry.dart';
import 'package:parking_management/features/lpr/domain/entities/lpr_event.dart';

import '../../../helpers/fake_lpr_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeLprRepository {
  _GatedRepository() {
    events = [fakeLprEvent(), fakeLprEvent(id: 2, plate: 'XYZ987')];
  }

  final reads = Gate();
  final writes = Gate();
  int confirmCalls = 0;

  @override
  Future<List<LprEvent>> listEvents({String status = 'pending'}) async {
    final rows = await super.listEvents(status: status);
    await reads.pass();
    return rows;
  }

  @override
  Future<ParkingSession> confirmEntry(ConfirmLprEntry command) async {
    confirmCalls++;
    await writes.pass();
    return super.confirmEntry(command);
  }
}

void main() {
  late _GatedRepository repository;

  setUp(() => repository = _GatedRepository());

  test('Failure: a failed refresh never reports the entry as failed', () async {
    final cubit = LprInboxCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    repository.listError = const NetworkFailure('offline');

    await cubit.confirm(const ConfirmLprEntry(eventId: 1));
    var state = cubit.state as LprInboxLoaded;
    expect(state.submission, isA<SubmissionSucceeded<ParkingSession>>());
    expect(state.events.map((event) => event.id), [2]);

    await cubit.dismiss(2);
    final empty = cubit.state as LprInboxEmpty;
    expect(empty.submission, isA<SubmissionSucceeded<void>>());
  });

  test('Security: a background poll never re-enables a running entry', () {
    fakeAsync((async) {
      final cubit = LprInboxCubit(repository)..startPolling();
      unawaited(cubit.load());
      async.flushMicrotasks();
      repository.writes.hold();
      unawaited(cubit.confirm(const ConfirmLprEntry(eventId: 1)));
      async.elapse(LprInboxCubit.pollInterval);
      expect(
        (cubit.state as LprInboxLoaded).submission,
        isA<SubmissionInProgress>(),
      );
      unawaited(cubit.confirm(const ConfirmLprEntry(eventId: 1)));
      async.flushMicrotasks();
      expect(repository.confirmCalls, 1);
      unawaited(cubit.close());
    });
  });

  test('Failure: a failed background poll keeps the cards on screen', () {
    fakeAsync((async) {
      final cubit = LprInboxCubit(repository)..startPolling();
      unawaited(cubit.load());
      async.flushMicrotasks();
      repository.listError = const NetworkFailure('offline');
      async.elapse(LprInboxCubit.pollInterval);

      expect((cubit.state as LprInboxLoaded).events, hasLength(2));
      unawaited(cubit.close());
    });
  });

  test('Security: a poll older than the entry never brings the card back', () {
    fakeAsync((async) {
      final cubit = LprInboxCubit(repository)..startPolling();
      unawaited(cubit.load());
      async.flushMicrotasks();
      repository.reads.hold();
      async.elapse(LprInboxCubit.pollInterval);
      repository.reads.open();
      unawaited(cubit.confirm(const ConfirmLprEntry(eventId: 1)));
      async.flushMicrotasks();
      repository.reads.release();
      async.flushMicrotasks();

      final state = cubit.state as LprInboxLoaded;
      expect(state.events.map((event) => event.id), [2]);
      unawaited(cubit.close());
    });
  });
}
