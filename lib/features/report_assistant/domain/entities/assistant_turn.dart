import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import 'assistant_answer.dart';
import 'assistant_progress.dart';

class AssistantTurn extends Equatable {
  const AssistantTurn({
    required this.id,
    required this.question,
    this.answer,
    this.failure,
    this.tools = const [],
    this.isRunning = false,
    this.isStopped = false,
  });

  final int id;
  final String question;
  final AssistantAnswer? answer;
  final Failure? failure;
  final List<ToolProgress> tools;
  final bool isRunning;

  /// The user stopped the attempt before its answer.
  final bool isStopped;

  /// [failure] and [isStopped] belong to one attempt: they are dropped unless
  /// they are given.
  AssistantTurn copyWith({
    AssistantAnswer? answer,
    Failure? failure,
    List<ToolProgress>? tools,
    bool? isRunning,
    bool isStopped = false,
  }) => AssistantTurn(
    id: id,
    question: question,
    answer: answer ?? this.answer,
    failure: failure,
    tools: tools ?? this.tools,
    isRunning: isRunning ?? this.isRunning,
    isStopped: isStopped,
  );

  @override
  List<Object?> get props => [
    id,
    question,
    answer,
    failure,
    tools,
    isRunning,
    isStopped,
  ];
}
