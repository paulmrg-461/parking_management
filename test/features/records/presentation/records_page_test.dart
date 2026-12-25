import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/records/application/records_cubit.dart';
import 'package:parking_management/core/widgets/error_state.dart';
import 'package:parking_management/features/evidence/application/session_evidence_loader.dart';
import 'package:parking_management/features/records/domain/entities/session_record.dart';
import 'package:parking_management/features/records/presentation/records_page.dart';

import 'package:parking_management/features/evidence/domain/repositories/session_evidence_repository.dart';

import '../../../helpers/fake_record_repository.dart';
import '../../../helpers/fake_session_evidence_repository.dart';
import '../../../helpers/gate.dart';
import '../../../helpers/test_app.dart';

Future<RecordsCubit> pumpPage(
  WidgetTester tester,
  FakeRecordRepository repository, {
  void Function(BuildContext, String)? onOpenHistory,
  SessionEvidenceRepository? evidence,
}) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cubit = RecordsCubit(repository, searchDebounce: Duration.zero);
  addTearDown(cubit.close);
  await tester.pumpWidget(
    testApp(
      BlocProvider<RecordsCubit>.value(
        value: cubit,
        child: RecordsPage(
          onOpenHistory: onOpenHistory,
          evidenceLoader: evidence == null
              ? null
              : SessionEvidenceLoader(evidence),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return cubit;
}

class _GatedRepository extends FakeRecordRepository {
  _GatedRepository(super.records);

  final reads = Gate();

  @override
  Future<SessionRecordPage> list({
    String plate = '',
    DateTime? from,
    DateTime? to,
    int offset = 0,
    int limit = 50,
  }) async {
    await reads.pass();
    return super.list(
      plate: plate,
      from: from,
      to: to,
      offset: offset,
      limit: limit,
    );
  }
}

/// One error snack is up; once it leaves, no second one was waiting.
Future<void> expectOneErrorSnack(WidgetTester tester) async {
  await tester.pumpAndSettle();
  expect(find.byType(SnackBar), findsOneWidget);
  await tester.pump(const Duration(seconds: 15));
  await tester.pumpAndSettle();
  expect(find.byType(SnackBar), findsNothing);
}

void main() {
  testWidgets('Success: the log lists entries and exits', (tester) async {
    await pumpPage(
      tester,
      FakeRecordRepository([
        sampleRecord(id: 1, plate: 'ABC123'),
        sampleRecord(
          id: 2,
          plate: 'LCR481',
          status: 'open',
          amountCharged: 0,
          durationSeconds: 1800,
        ),
      ]),
    );

    expect(find.text('2 registros'), findsOneWidget);
    expect(find.text('ABC123'), findsNWidgets(2));
    expect(find.text('LCR481'), findsOneWidget);
    expect(find.text('Dentro'), findsWidgets);
    expect(find.textContaining('5.000'), findsOneWidget);
  });

  testWidgets('Success: filtering by plate asks the server', (tester) async {
    final repository = FakeRecordRepository([
      sampleRecord(id: 1, plate: 'ABC123'),
      sampleRecord(id: 2, plate: 'LCR481'),
    ]);
    await pumpPage(tester, repository);

    await tester.enterText(find.widgetWithText(TextField, 'Placa'), 'LCR');
    await tester.pumpAndSettle();

    expect(repository.lastPlate, 'LCR');
    expect(find.text('1 registros'), findsOneWidget);
    expect(find.text('LCR481'), findsOneWidget);
    // The hint shows the sample plate; no record row remains.
    expect(find.text('\$2.500'), findsNothing);

    await tester.tap(find.text('Limpiar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('2 registros'), findsOneWidget);
  });

  testWidgets('Success: tapping a record opens the vehicle history', (
    tester,
  ) async {
    String? opened;
    await pumpPage(
      tester,
      FakeRecordRepository([sampleRecord(id: 1, plate: 'ABC123')]),
      onOpenHistory: (_, plate) => opened = plate,
    );

    await tester.tap(find.text('ABC123').last);
    await tester.pumpAndSettle();

    expect(opened, 'ABC123');
  });

  testWidgets('Success: a record with photos opens the evidence viewer', (
    tester,
  ) async {
    final evidence = FakeSessionEvidenceRepository();
    await pumpPage(
      tester,
      FakeRecordRepository([sampleRecord(id: 1, photoCount: 2)]),
      evidence: evidence,
    );

    expect(find.text('Evidencias (2)'), findsOneWidget);
    await tester.tap(find.text('Evidencias (2)'));
    await tester.pumpAndSettle();

    expect(find.text('Evidencias de ABC123'), findsOneWidget);
    expect(evidence.calls, 1);
  });

  testWidgets('Failure: an unknown plate shows the empty state', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeRecordRepository([sampleRecord(id: 1, plate: 'ABC123')]),
    );

    await tester.enterText(find.widgetWithText(TextField, 'Placa'), 'ZZZ');
    await tester.pumpAndSettle();

    expect(find.text('Sin registros para «ZZZ»'), findsOneWidget);
  });

  testWidgets('Success: a range preset filters the log', (tester) async {
    final repository = FakeRecordRepository([
      sampleRecord(id: 1, plate: 'ABC123', entryTime: DateTime.now()),
      sampleRecord(id: 2, plate: 'ABC124', entryTime: DateTime(2026, 1, 1)),
    ]);
    await pumpPage(tester, repository);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Hoy'));
    await tester.pumpAndSettle();

    expect(repository.lastFrom, isNotNull);
    expect(find.text('1 registros'), findsOneWidget);
    expect(find.text('ABC124'), findsNothing);
  });

  testWidgets('Success: copying the CSV confirms with a snack', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpPage(
      tester,
      FakeRecordRepository([sampleRecord(id: 1, plate: 'ABC123')]),
    );

    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copiar CSV'));
    await tester.pumpAndSettle();

    expect(find.text('CSV copiado al portapapeles'), findsOneWidget);
  });

  testWidgets('Failure: exporting an empty filter asks for data', (
    tester,
  ) async {
    await pumpPage(tester, FakeRecordRepository());

    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copiar CSV'));
    await tester.pumpAndSettle();

    expect(find.text('No hay registros para exportar'), findsOneWidget);
  });

  group('a failure is announced once per attempt', () {
    late _GatedRepository repository;

    setUp(() {
      repository = _GatedRepository([
        for (var i = 1; i <= 60; i++) sampleRecord(id: i, plate: 'ABC$i'),
      ]);
    });

    testWidgets('Failure: exporting twice', (tester) async {
      final cubit = await pumpPage(tester, repository);
      repository.error = const NetworkFailure('offline');

      unawaited(cubit.exportAll());
      await expectOneErrorSnack(tester);
      unawaited(cubit.exportAll());
      await expectOneErrorSnack(tester);
    });

    testWidgets('Failure: loading more twice', (tester) async {
      final cubit = await pumpPage(tester, repository);
      repository.error = const NetworkFailure('offline');

      unawaited(cubit.loadMore());
      await expectOneErrorSnack(tester);
      unawaited(cubit.loadMore());
      await expectOneErrorSnack(tester);
    });

    testWidgets('Failure: an export that fails during a reload', (
      tester,
    ) async {
      final cubit = await pumpPage(tester, repository);
      repository.reads.hold();
      unawaited(cubit.exportAll());
      unawaited(cubit.load());
      await tester.pump();

      repository.reads.fail(const NetworkFailure('offline'));
      await tester.pump();
      await tester.pump();
      repository.reads.release();
      await expectOneErrorSnack(tester);
      expect(find.text('60 registros'), findsOneWidget);
    });

    testWidgets('Failure: an export while the list itself failed', (
      tester,
    ) async {
      repository.error = const NetworkFailure('offline');
      final cubit = await pumpPage(tester, repository);
      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);

      unawaited(cubit.exportAll());
      await expectOneErrorSnack(tester);
      expect(find.byType(ErrorState), findsOneWidget);
    });
  });
}
