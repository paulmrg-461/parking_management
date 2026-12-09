import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/evidence/application/evidence_cubit.dart';
import 'package:parking_management/features/evidence/domain/entities/public_evidence.dart';
import 'package:parking_management/features/evidence/presentation/public_evidence_page.dart';

import '../../../helpers/fake_evidence_repository.dart';
import '../../../helpers/test_app.dart';

Future<void> pumpPage(
  WidgetTester tester,
  FakeEvidenceRepository repository, {
  int? sessionId = 43,
  String? plate = 'ABC123',
  String? token,
}) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cubit = EvidenceCubit(repository);
  addTearDown(cubit.close);
  await tester.pumpWidget(
    testApp(
      BlocProvider<EvidenceCubit>.value(
        value: cubit,
        child: PublicEvidencePage(
          sessionId: sessionId,
          plate: plate,
          token: token,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Success: lists the photos and videos behind the plate', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeEvidenceRepository(
        evidence: PublicEvidence(
          plate: 'ABC123',
          entryTime: DateTime(2026, 10, 28, 8),
          lotId: 1,
          photos: [
            EvidenceMedia(url: 'https://x/1.jpg', takenAt: DateTime(2026)),
            EvidenceMedia(url: 'https://x/2.jpg', takenAt: DateTime(2026)),
          ],
          videos: [
            EvidenceMedia(
              url: 'https://x/1.mp4',
              takenAt: DateTime(2026),
              durationSeconds: 42,
            ),
          ],
        ),
      ),
    );

    expect(find.text('ABC123'), findsOneWidget);
    expect(find.text('Clave de acceso: ABC123'), findsOneWidget);
    expect(find.text('Fotos (2)'), findsOneWidget);
    expect(find.text('Videos (1)'), findsOneWidget);
    expect(find.text('Ver video'), findsOneWidget);
    expect(find.byKey(const Key('evidence_policies')), findsOneWidget);
  });

  testWidgets('Success: shows the parked time and the estimated amount', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeEvidenceRepository(
        evidence: PublicEvidence(
          plate: 'ABC123',
          entryTime: DateTime(2026, 10, 28, 8),
          lotId: 1,
          summary: const PublicSessionSummary(
            sessionId: 43,
            status: 'open',
            durationSeconds: 7500,
            currency: 'COP',
            amount: 150000,
          ),
        ),
      ),
    );

    expect(find.text('Tiempo en el parqueadero'), findsOneWidget);
    expect(find.text('2 h 5 min'), findsOneWidget);
    expect(find.text('Valor estimado'), findsOneWidget);
    expect(find.text('\$150.000'), findsOneWidget);
    expect(find.text('Puede cambiar hasta la salida'), findsOneWidget);
  });

  testWidgets('Success: shows the lot identity, phone and WhatsApp action', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeEvidenceRepository(
        evidence: PublicEvidence(
          plate: 'ABC123',
          entryTime: DateTime(2026, 10, 28, 8),
          lotId: 1,
          lot: const PublicLotContact(
            id: 1,
            name: 'Parqueadero Central',
            phone: '+57 300 111 2233',
            whatsapp: '+57 300 111 2233',
            address: 'Cra 7 #12-34',
            schedule: '24 horas',
          ),
        ),
      ),
    );

    expect(find.text('Parqueadero Central'), findsOneWidget);
    expect(find.textContaining('Cra 7'), findsOneWidget);
    expect(find.text('Llamar al parqueadero'), findsOneWidget);
    expect(find.text('Escribir por WhatsApp'), findsOneWidget);
    expect(find.byKey(const Key('evidence_book')), findsOneWidget);
  });

  testWidgets('Failure: a wrong or incomplete link explains the key', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeEvidenceRepository(),
      sessionId: null,
      plate: null,
    );

    expect(
      find.text('Este enlace no es válido o la placa no coincide.'),
      findsOneWidget,
    );
  });

  testWidgets('Success: an empty session shows the empty state', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeEvidenceRepository(
        evidence: PublicEvidence(
          plate: 'ABC123',
          entryTime: DateTime(2026, 10, 28, 8),
        ),
      ),
    );

    expect(find.text('Este ingreso no tiene fotos ni videos.'), findsOneWidget);
  });

  testWidgets('Security: without the plate in the link it asks for the key', (
    tester,
  ) async {
    final repository = FakeEvidenceRepository(
      evidence: PublicEvidence(
        plate: 'ABC123',
        entryTime: DateTime(2026, 10, 28, 8),
      ),
    );
    await pumpPage(tester, repository, plate: null);

    expect(find.byKey(const Key('evidence_plate')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('evidence_plate')), 'abc123');
    await tester.tap(find.byKey(const Key('evidence_unlock')));
    await tester.pumpAndSettle();

    expect(repository.lastPlate, 'ABC123');
    expect(find.text('Clave de acceso: ABC123'), findsOneWidget);
  });

  testWidgets('Success: a receipt token opens the page without the plate', (
    tester,
  ) async {
    final repository = FakeEvidenceRepository();
    await pumpPage(
      tester,
      repository,
      sessionId: null,
      plate: null,
      token: 'a' * 32,
    );

    expect(repository.lastToken, 'a' * 32);
    expect(find.byKey(const Key('evidence_plate')), findsNothing);
  });

  testWidgets('Security: an invalid session id never unlocks the page', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeEvidenceRepository(),
      sessionId: null,
      plate: null,
    );

    expect(
      find.text('Este enlace no es válido o la placa no coincide.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('evidence_plate')), findsNothing);
  });

  testWidgets('Failure: an empty plate says so instead of doing nothing', (
    tester,
  ) async {
    final repository = FakeEvidenceRepository();
    await pumpPage(tester, repository, plate: null);

    await tester.tap(find.byKey(const Key('evidence_unlock')));
    await tester.pumpAndSettle();

    expect(
      find.text('Escribe la placa del recibo para continuar.'),
      findsOneWidget,
    );
    expect(repository.calls, 0);
  });

  testWidgets('Failure: a connection error offers a retry, not "invalid"', (
    tester,
  ) async {
    final repository = FakeEvidenceRepository(error: const NetworkFailure());
    await pumpPage(tester, repository);

    expect(
      find.textContaining('No pudimos cargar las evidencias'),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsOneWidget);

    repository.error = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.text('Clave de acceso: ABC123'), findsOneWidget);
  });

  testWidgets('Success: a photo opens a zoomable in-page viewer', (
    tester,
  ) async {
    await pumpPage(
      tester,
      FakeEvidenceRepository(
        evidence: PublicEvidence(
          plate: 'ABC123',
          entryTime: DateTime(2026, 10, 28, 8),
          photos: [
            EvidenceMedia(
              url: 'https://x/1.jpg',
              takenAt: DateTime(2026, 10, 28, 8, 5),
            ),
          ],
        ),
      ),
    );

    expect(find.textContaining('Tomada'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp('Foto 1 de 1')));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('Abrir original'), findsOneWidget);
    await tester.tap(find.byKey(const Key('evidence_viewer_close')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });
}
