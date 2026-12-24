import 'package:flutter_test/flutter_test.dart';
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
}
