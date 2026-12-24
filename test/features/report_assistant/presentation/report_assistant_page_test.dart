import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/widgets/skeleton.dart';
import 'package:parking_management/features/report_assistant/application/report_assistant_cubit.dart';
import 'package:parking_management/features/report_assistant/domain/entities/assistant_answer.dart';
import 'package:parking_management/features/report_assistant/domain/entities/assistant_progress.dart';
import 'package:parking_management/features/report_assistant/domain/entities/assistant_status.dart';
import 'package:parking_management/features/report_assistant/domain/repositories/report_assistant_repository.dart';
import 'package:parking_management/features/report_assistant/presentation/answer_export.dart';
import 'package:parking_management/features/report_assistant/presentation/report_assistant_page.dart';
import 'package:parking_management/features/report_assistant/infrastructure/report_assistant_remote_data_source.dart';
import 'package:parking_management/features/report_assistant/infrastructure/report_assistant_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

import '../../../helpers/fake_report_assistant_repository.dart';
import '../../../helpers/test_app.dart';

Future<ReportAssistantCubit> _pump(
  WidgetTester tester,
  ReportAssistantRepository repository, {
  Size size = const Size(900, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cubit = ReportAssistantCubit(repository);
  addTearDown(cubit.close);
  await cubit.load();
  await tester.pumpWidget(
    testApp(
      BlocProvider<ReportAssistantCubit>.value(
        value: cubit,
        child: const ReportAssistantPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return cubit;
}

void main() {
  testWidgets('shows skeleton while loading', (tester) async {
    final cubit = ReportAssistantCubit(FakeReportAssistantRepository());
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(
        BlocProvider<ReportAssistantCubit>.value(
          value: cubit,
          child: const ReportAssistantPage(),
        ),
      ),
    );
    expect(find.byType(SkeletonList), findsOneWidget);
  });

  testWidgets('empty state shows suggestions and tapping one asks it', (
    tester,
  ) async {
    final repository = FakeReportAssistantRepository();
    await _pump(tester, repository);

    expect(find.text('Prueba con'), findsOneWidget);
    await tester.tap(find.byKey(const Key('assistant_suggestion_0')));
    await tester.pumpAndSettle();

    expect(repository.askCalls, 1);
    expect(find.byKey(const Key('assistant_answer_card')), findsOneWidget);
    expect(find.textContaining(r'$4.820.000'), findsWidgets);
  });

  testWidgets('shows the not configured state without retry', (tester) async {
    await _pump(
      tester,
      FakeReportAssistantRepository(
        statusResult: const AssistantStatus(configured: false),
      ),
    );

    expect(find.text('El asistente no está activado'), findsOneWidget);
    expect(find.text('Reintentar'), findsNothing);
  });

  testWidgets('shows an error state with retry on status failure', (
    tester,
  ) async {
    final repository = FakeReportAssistantRepository()
      ..statusError = const NetworkFailure('offline');
    await _pump(tester, repository);

    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('composer sends the typed question', (tester) async {
    final repository = FakeReportAssistantRepository();
    await _pump(tester, repository);

    await tester.enterText(
      find.byKey(const Key('assistant_composer')),
      '¿Cuánto entró hoy?',
    );
    await tester.tap(find.byKey(const Key('assistant_send')));
    await tester.pumpAndSettle();

    expect(repository.lastQuestion, '¿Cuánto entró hoy?');
  });

  testWidgets('copy answer puts the text on the clipboard', (tester) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          calls.add(call);
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    final repository = FakeReportAssistantRepository();
    await _pump(tester, repository);
    await tester.tap(find.byKey(const Key('assistant_suggestion_0')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('assistant_copy_answer')));
    await tester.pump();

    expect(calls.any((call) => call.method == 'Clipboard.setData'), isTrue);
  });

  test('csv export keeps raw integers and escapes labels', () {
    final answer = sampleAnswer();
    final csv = answerFiguresCsv(answer);
    expect(csv.split('\n').first, 'label,unit,value,rpc,path');
    expect(csv, contains('4820000'));
    expect(csv.contains(r'$'), isFalse);
  });

  testWidgets('meets tap target guidelines', (tester) async {
    await _pump(tester, FakeReportAssistantRepository());
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });

  testWidgets('a failed turn shows retry and reasks', (tester) async {
    final repository = FakeReportAssistantRepository(
      events: const [AssistantError('AiTimeoutError')],
    );
    await _pump(tester, repository);
    await tester.tap(find.byKey(const Key('assistant_suggestion_0')));
    await tester.pumpAndSettle();

    expect(find.textContaining('tardó demasiado'), findsOneWidget);
    await tester.tap(find.byKey(const Key('assistant_retry_1')));
    await tester.pumpAndSettle();
    expect(repository.askCalls, 2);
  });

  testWidgets('tapping a figure opens its source sheet', (tester) async {
    final repository = FakeReportAssistantRepository();
    await _pump(tester, repository);
    await tester.tap(find.byKey(const Key('assistant_suggestion_0')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('assistant_figure_f1')));
    await tester.pumpAndSettle();

    expect(find.textContaining('report_revenue'), findsOneWidget);
    expect(find.textContaining('by_category'), findsOneWidget);
  });

  testWidgets('a clarification answer shows its status chip', (tester) async {
    final answer = AssistantAnswer(
      status: AnswerStatus.needsClarification,
      headline: sampleAnswer().headline,
      explanation: sampleAnswer().explanation,
      figures: sampleAnswer().figures,
    );
    final repository = FakeReportAssistantRepository(
      events: [
        AssistantAnswered(answer),
        const AssistantDone(remainingRequests: 99),
      ],
    );
    await _pump(tester, repository);
    await tester.tap(find.byKey(const Key('assistant_suggestion_0')));
    await tester.pumpAndSettle();

    expect(find.text('Necesito un dato más'), findsOneWidget);
  });

  group('stopping an answer', () {
    const stop = Key('assistant_stop');
    const composer = Key('assistant_composer');

    Future<OpenReportAssistantRepository> pumpRunning(
      WidgetTester tester, {
      Size size = const Size(900, 1600),
    }) async {
      final repository = OpenReportAssistantRepository();
      addTearDown(() {
        for (final run in repository.runs) {
          unawaited(run.close());
        }
      });
      await _pump(tester, repository, size: size);
      expect(find.byKey(stop), findsNothing);
      await tester.enterText(find.byKey(composer), '¿Cuánto entró hoy?');
      await tester.tap(find.byKey(const Key('assistant_send')));
      await tester.pumpAndSettle();
      return repository;
    }

    testWidgets('Success: stop settles the turn and offers a retry', (
      tester,
    ) async {
      final repository = await pumpRunning(tester);

      await tester.tap(find.byKey(stop));
      await tester.pumpAndSettle();

      expect(repository.runs.single.hasListener, isFalse);
      expect(find.byKey(stop), findsNothing);
      expect(find.text('Consultando tus reportes…'), findsNothing);
      expect(find.text('Detuviste esta respuesta.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('assistant_retry_1')));
      await tester.pumpAndSettle();
      expect(repository.askCalls, 2);
      expect(repository.lastQuestion, '¿Cuánto entró hoy?');
      expect(find.text('Detuviste esta respuesta.'), findsNothing);
      expect(find.byKey(stop), findsOneWidget);
    });

    testWidgets('Success: the keyboard reaches and presses stop', (
      tester,
    ) async {
      final repository = await pumpRunning(tester);
      bool stopFocused() {
        final focused = FocusManager.instance.primaryFocus?.context;
        return focused != null &&
            find
                .ancestor(
                  of: find.byWidget(focused.widget),
                  matching: find.byKey(stop),
                )
                .evaluate()
                .isNotEmpty;
      }

      for (var i = 0; i < 12 && !stopFocused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(stopFocused(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(repository.runs.single.hasListener, isFalse);
      expect(find.text('Detuviste esta respuesta.'), findsOneWidget);
    });

    testWidgets('Failure: text typed during a run is kept, not dropped', (
      tester,
    ) async {
      final repository = await pumpRunning(tester);

      await tester.enterText(find.byKey(composer), 'Otra pregunta');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(repository.askCalls, 1);
      expect(find.text('Otra pregunta'), findsOneWidget);
      final send = tester.widget<FilledButton>(
        find.byKey(const Key('assistant_send')),
      );
      expect(send.onPressed, isNull);
    });

    testWidgets('Failure: no other turn can be retried during a run', (
      tester,
    ) async {
      final repository = await pumpRunning(tester);
      await tester.tap(find.byKey(stop));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(composer), 'Otra pregunta');
      await tester.tap(find.byKey(const Key('assistant_send')));
      await tester.pumpAndSettle();

      final retry = tester.widget<TextButton>(
        find.byKey(const Key('assistant_retry_1')),
      );
      expect(retry.onPressed, isNull);
      expect(repository.askCalls, 2);
    });

    testWidgets('A11y: stop and the stopped turn have labels and 48 dp', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpRunning(tester, size: const Size(360, 800));

      Future<void> meetsAll() async {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }

      expect(find.bySemanticsLabel('Detener respuesta'), findsOneWidget);
      expect(tester.getSize(find.byKey(stop)).height, greaterThanOrEqualTo(48));
      await meetsAll();
      await tester.tap(find.byKey(stop));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('Detuviste esta respuesta.')),
        isSemantics(isLiveRegion: true),
      );
      await meetsAll();
      semantics.dispose();
    });
  });

  testWidgets('Security: an expired session is named, not a wrong PIN', (
    tester,
  ) async {
    final expired = SupabaseReportAssistantRemoteDataSource(
      (name, body, {headers}) async => throw const FunctionException(
        status: 401,
        details: {'message': 'InvalidTokenError'},
      ),
    );

    await _pump(tester, ReportAssistantRepositoryImpl(expired));

    expect(
      find.text('Tu sesión expiró. Vuelve a iniciar sesión'),
      findsOneWidget,
    );
    expect(find.text('Usuario o PIN incorrectos'), findsNothing);
  });
}
