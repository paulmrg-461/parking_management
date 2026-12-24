import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/report_assistant/domain/entities/assistant_status.dart';
import 'package:parking_management/features/report_assistant/application/report_assistant_cubit.dart';
import 'package:parking_management/features/report_assistant/domain/entities/assistant_progress.dart';
import 'package:parking_management/features/report_assistant/domain/entities/assistant_turn.dart';

import '../../../helpers/fake_report_assistant_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeReportAssistantRepository {
  final answers = Gate();

  @override
  Stream<AssistantEvent> ask(
    AssistantQuestion question,
    List<AssistantTurn> history,
  ) async* {
    final events = super.ask(question, history);
    await for (final event in events) {
      await answers.pass();
      yield event;
    }
  }
}

/// A source whose cancel never completes, like a request waiting for bytes.
class _SlowRepository extends FakeReportAssistantRepository {
  _SlowRepository(this._events);

  final Stream<AssistantEvent> _events;

  @override
  Stream<AssistantEvent> ask(
    AssistantQuestion question,
    List<AssistantTurn> history,
  ) => _events;
}

void main() {
  test('Security: a double retry spends one request of the quota', () async {
    final repository = _GatedRepository();
    final cubit = ReportAssistantCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    await cubit.ask('Revenue?');
    final asked = repository.askCalls;
    repository.answers.hold();
    final first = cubit.retry(1);
    final second = cubit.retry(1);
    await pumpEventQueue();
    final calls = repository.askCalls;
    repository.answers.open();
    while (repository.answers.waiting > 0) {
      repository.answers.release();
    }
    await Future.wait([first, second]);

    expect(calls - asked, 1);
  });

  group('stopping a run', () {
    late OpenReportAssistantRepository repository;
    late ReportAssistantCubit cubit;

    setUp(() async {
      repository = OpenReportAssistantRepository();
      cubit = ReportAssistantCubit(repository);
      await cubit.load();
    });

    tearDown(() => cubit.close());

    AssistantReady ready() => cubit.state as AssistantReady;

    test('Success: cancel stops the stream and settles the turn', () async {
      final asking = cubit.ask('Revenue?');
      await pumpEventQueue();
      cubit.cancel();
      await pumpEventQueue();

      expect(repository.runs.single.hasListener, isFalse);
      expect(ready().turns.single.isRunning, isFalse);
      await expectLater(asking.timeout(const Duration(seconds: 1)), completes);
    });

    test('Success: a cancelled turn reads as stopped, not failed', () async {
      unawaited(cubit.ask('Revenue?'));
      await pumpEventQueue();
      expect(ready().turns.single.isStopped, isFalse);
      cubit.cancel();

      expect(ready().turns.single.isStopped, isTrue);
      expect(ready().turns.single.failure, isNull);
    });

    test('Success: retrying a stopped turn drops the stopped mark', () async {
      unawaited(cubit.ask('Revenue?'));
      await pumpEventQueue();
      cubit.cancel();
      unawaited(cubit.retry(ready().turns.single.id));
      await pumpEventQueue();
      expect(ready().turns.single.isStopped, isFalse);

      repository.runs.last.add(AssistantAnswered(sampleAnswer()));
      await repository.runs.last.close();
      await pumpEventQueue();
      expect(ready().turns.single.answer, isNotNull);
      expect(ready().turns.single.isStopped, isFalse);
    });

    test('Failure: cancel after the answer keeps it as answered', () async {
      unawaited(cubit.ask('Revenue?'));
      repository.runs.single.add(AssistantAnswered(sampleAnswer()));
      await pumpEventQueue();
      cubit.cancel();

      expect(ready().turns.single.answer, isNotNull);
      expect(ready().turns.single.isStopped, isFalse);
    });

    test('Security: no late event changes the state after cancel', () async {
      unawaited(cubit.ask('Revenue?'));
      await pumpEventQueue();
      repository.runs.single.add(const AssistantStarted(1));
      cubit.cancel();
      final cancelled = cubit.state;
      repository.runs.single
        ..add(AssistantAnswered(sampleAnswer()))
        ..add(const AssistantDone(remainingRequests: 5))
        ..addError(const NetworkFailure('offline'));
      await pumpEventQueue();

      expect(cubit.state, cancelled);
    });

    test('Success: a question after cancel owns the running flag', () async {
      unawaited(cubit.ask('Old?'));
      await pumpEventQueue();
      cubit.cancel();
      unawaited(cubit.ask('New?'));
      unawaited(repository.runs.first.close());
      await pumpEventQueue();
      unawaited(cubit.ask('Dropped while the new one runs'));
      await pumpEventQueue();
      expect(repository.askCalls, 2);

      repository.runs.last.add(AssistantAnswered(sampleAnswer()));
      await repository.runs.last.close();
      await pumpEventQueue();
      expect(ready().turns.map((turn) => turn.question), ['Old?', 'New?']);
      expect(ready().turns.first.answer, isNull);
      expect(ready().turns.last.answer, isNotNull);
      expect(ready().turns.last.isRunning, isFalse);
    });

    test('Success: a cancelled turn can be retried', () async {
      unawaited(cubit.ask('Revenue?'));
      await pumpEventQueue();
      cubit.cancel();
      unawaited(cubit.retry(ready().turns.single.id));
      await pumpEventQueue();

      expect(repository.askCalls, 2);
      expect(ready().turns.single.isRunning, isTrue);
    });

    test('Success: clear stops the run so a new question works', () async {
      unawaited(cubit.ask('Old?'));
      await pumpEventQueue();
      cubit.clear();
      unawaited(cubit.ask('New?'));
      await pumpEventQueue();

      expect(repository.runs.first.hasListener, isFalse);
      expect(ready().turns.single.question, 'New?');
    });

    test('Success: a successful retry clears the old error', () async {
      unawaited(cubit.ask('Revenue?'));
      repository.runs.last.add(const AssistantError('AiTimeoutError'));
      await repository.runs.last.close();
      await pumpEventQueue();
      expect(ready().turns.single.failure?.code, 'AiTimeoutError');

      unawaited(cubit.retry(ready().turns.single.id));
      await pumpEventQueue();
      expect(ready().turns.single.failure, isNull);

      repository.runs.last.add(AssistantAnswered(sampleAnswer()));
      await repository.runs.last.close();
      await pumpEventQueue();
      expect(ready().turns.single.failure, isNull);
      expect(ready().turns.single.answer, isNotNull);
    });

    test('Failure: a stream without an answer fails the turn', () async {
      final asking = cubit.ask('Revenue?');
      repository.runs.single.add(const AssistantDone(remainingRequests: 9));
      await repository.runs.single.close();
      await asking;

      expect(ready().turns.single.isRunning, isFalse);
      expect(ready().turns.single.failure?.code, 'AiUpstreamError');
      expect(ready().status.remainingRequests, 9);
    });

    test('Failure: an unexpected error fails the turn', () async {
      final asking = cubit.ask('Revenue?');
      repository.runs.single.addError(StateError('connection reset'));
      await asking;

      expect(ready().turns.single.isRunning, isFalse);
      expect(ready().turns.single.failure?.code, 'AiUpstreamError');
      unawaited(cubit.retry(ready().turns.single.id));
      expect(repository.askCalls, 2);
    });

    test('Failure: an error after the answer keeps the answer', () async {
      final asking = cubit.ask('Revenue?');
      repository.runs.single
        ..add(AssistantAnswered(sampleAnswer()))
        ..addError(StateError('connection reset'));
      await asking;

      expect(ready().turns.single.answer, isNotNull);
      expect(ready().turns.single.failure, isNull);
    });

    test('Failure: closing during a run stops the stream', () async {
      final asking = cubit.ask('Revenue?');
      await pumpEventQueue();
      final open = cubit.state;
      await cubit.close();
      repository.runs.single.add(AssistantAnswered(sampleAnswer()));
      await pumpEventQueue();

      expect(repository.runs.single.hasListener, isFalse);
      expect(cubit.state, open);
      await expectLater(asking.timeout(const Duration(seconds: 1)), completes);
    });

    test('Failure: closing never waits for a slow stream to stop', () async {
      final slow = StreamController<AssistantEvent>(
        onCancel: () => Completer<void>().future,
      );
      final slowCubit = ReportAssistantCubit(_SlowRepository(slow.stream));
      await slowCubit.load();
      unawaited(slowCubit.ask('Revenue?'));
      await pumpEventQueue();

      await expectLater(
        slowCubit.close().timeout(const Duration(seconds: 1)),
        completes,
      );
      expect(slow.hasListener, isFalse);
      unawaited(slow.close());
    });
  });
}
