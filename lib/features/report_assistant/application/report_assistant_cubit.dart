import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../domain/entities/assistant_progress.dart';
import '../domain/entities/assistant_status.dart';
import '../domain/entities/assistant_turn.dart';
import '../domain/repositories/report_assistant_repository.dart';

sealed class ReportAssistantState extends Equatable {
  const ReportAssistantState();

  @override
  List<Object?> get props => const [];
}

final class AssistantLoading extends ReportAssistantState {
  const AssistantLoading();
}

final class AssistantNotConfigured extends ReportAssistantState {
  const AssistantNotConfigured();
}

final class AssistantFailure extends ReportAssistantState {
  const AssistantFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

final class AssistantReady extends ReportAssistantState {
  const AssistantReady(this.turns, this.status);

  final List<AssistantTurn> turns;
  final AssistantStatus status;

  AssistantReady copyWith({
    List<AssistantTurn>? turns,
    AssistantStatus? status,
  }) => AssistantReady(turns ?? this.turns, status ?? this.status);

  @override
  List<Object?> get props => [turns, status];
}

class ReportAssistantCubit extends ResilientCubit<ReportAssistantState> {
  ReportAssistantCubit(this._repository) : super(const AssistantLoading());

  /// The stream ended or broke before an answer.
  static const _noAnswer = ValidationFailure(
    'AiUpstreamError',
    'AiUpstreamError',
  );

  final ReportAssistantRepository _repository;

  /// The open run: its stream and the future its caller awaits.
  StreamSubscription<AssistantEvent>? _subscription;
  Completer<void>? _finished;
  int _nextId = 1;

  /// A question asked meanwhile is ignored.
  bool get isRunning => _subscription != null;

  Future<void> load() async {
    emit(const AssistantLoading());
    try {
      final status = await _repository.status();
      emit(
        status.configured
            ? AssistantReady(const [], status)
            : const AssistantNotConfigured(),
      );
    } on Failure catch (failure) {
      emit(AssistantFailure(failure));
    }
  }

  Future<void> ask(String text) async {
    final current = state;
    if (current is! AssistantReady || isRunning) {
      return;
    }
    final question = text.trim();
    if (question.isEmpty || current.status.remainingRequests == 0) {
      return;
    }
    final turn = AssistantTurn(
      id: _nextId++,
      question: question,
      isRunning: true,
    );
    final withTurn = current.copyWith(turns: [...current.turns, turn]);
    emit(withTurn);
    await _run(question, turn.id);
  }

  Future<void> retry(int turnId) async {
    final current = state;
    if (current is! AssistantReady || isRunning) {
      return;
    }
    final turn = current.turns.firstWhere(
      (item) => item.id == turnId,
      orElse: () => AssistantTurn(id: turnId, question: ''),
    );
    if (turn.question.isEmpty) {
      return;
    }
    emit(
      current.copyWith(
        turns: [
          for (final item in current.turns)
            if (item.id == turnId)
              item.copyWith(isRunning: true, failure: null, tools: const [])
            else
              item,
        ],
      ),
    );
    await _run(turn.question, turnId);
  }

  Future<void> _run(String question, int turnId) async {
    final current = state;
    if (current is! AssistantReady) {
      return;
    }
    final history = current.turns
        .where((turn) => turn.answer != null && turn.id != turnId)
        .toList();
    final finished = _finished = Completer<void>();
    _subscription = _repository
        .ask(AssistantQuestion(text: question), history)
        .listen(
          (event) => _onEvent(turnId, event),
          onError: (Object error, StackTrace stack) =>
              _onError(turnId, error, stack),
          onDone: () => _endRun(turnId, _noAnswer),
        );
    await finished.future;
  }

  /// Stops listening and frees the cubit for the next question. The
  /// cancellation is not awaited: a source waiting for bytes may only finish
  /// it later, and a cancelled subscription delivers nothing more anyway.
  void _stopRun() {
    final finished = _finished;
    _subscription?.cancel().ignore();
    _subscription = null;
    _finished = null;
    finished?.complete();
  }

  void _onError(int turnId, Object error, StackTrace stack) {
    if (error is! Failure) {
      addError(error, stack);
    }
    _endRun(turnId, error is Failure ? error : _noAnswer);
  }

  /// The stream is over: a turn still waiting for its answer fails with
  /// [failure], so it can be retried.
  void _endRun(int turnId, Failure failure) {
    _failRunningTurn(turnId, failure);
    _stopRun();
  }

  void _onEvent(int turnId, AssistantEvent event) {
    final latest = state;
    if (latest is! AssistantReady ||
        !latest.turns.any((turn) => turn.id == turnId)) {
      _stopRun();
      return;
    }
    if (event case AssistantError(code: 'AiUnavailableError')) {
      emit(const AssistantNotConfigured());
      _stopRun();
      return;
    }
    emit(
      latest.copyWith(
        turns: [
          for (final turn in latest.turns)
            if (turn.id == turnId) _applyEvent(turn, event) else turn,
        ],
        status: event is AssistantDone
            ? latest.status.copyWith(
                remainingRequests: event.remainingRequests,
                remainingTokens: event.remainingTokens,
              )
            : null,
      ),
    );
  }

  AssistantTurn _applyEvent(AssistantTurn turn, AssistantEvent event) =>
      switch (event) {
        AssistantStarted() || AssistantDone() => turn,
        AssistantToolEvent(:final progress) => turn.copyWith(
          tools: _mergeTool(turn.tools, progress),
        ),
        AssistantAnswered(:final answer) => turn.copyWith(
          answer: answer,
          isRunning: false,
        ),
        AssistantError(:final code) => turn.copyWith(
          isRunning: false,
          failure: ValidationFailure(code, code),
        ),
        AssistantMalformed() => turn.copyWith(
          isRunning: false,
          failure: const ValidationFailure(
            'AiAnswerInvalidError',
            'AiAnswerInvalidError',
          ),
        ),
      };

  List<ToolProgress> _mergeTool(
    List<ToolProgress> tools,
    ToolProgress progress,
  ) {
    if (!tools.any((tool) => tool.callId == progress.callId)) {
      return [...tools, progress];
    }
    return [
      for (final tool in tools)
        if (tool.callId == progress.callId)
          tool.copyWith(
            state: progress.state,
            ms: progress.ms,
            code: progress.code,
          )
        else
          tool,
    ];
  }

  void _failRunningTurn(int turnId, Failure failure) {
    final current = state;
    if (current is! AssistantReady) {
      return;
    }
    emit(
      current.copyWith(
        turns: [
          for (final turn in current.turns)
            if (turn.id == turnId && turn.isRunning)
              turn.copyWith(isRunning: false, failure: failure)
            else
              turn,
        ],
      ),
    );
  }

  /// Stops the open run; its turn stays in the chat, marked as stopped.
  void cancel() {
    _stopRun();
    final current = state;
    if (current is AssistantReady) {
      emit(
        current.copyWith(
          turns: [
            for (final turn in current.turns)
              if (turn.isRunning)
                turn.copyWith(isRunning: false, isStopped: true)
              else
                turn,
          ],
        ),
      );
    }
  }

  void clear() {
    _stopRun();
    final current = state;
    if (current is AssistantReady) {
      emit(current.copyWith(turns: const []));
    }
  }

  @override
  Future<void> close() async {
    _stopRun();
    await super.close();
  }
}
