import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_customer.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_outcome.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_settings.dart';
import 'package:parking_management/features/invoicing/presentation/fiscal_notice_controller.dart';
import 'package:parking_management/features/invoicing/presentation/widgets/fiscal_notice.dart';

import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/test_app.dart';

const _customer = FiscalCustomer(
  documentType: FiscalIdType.nit,
  documentNumber: '900123456',
  name: 'Ana SAS',
  email: 'ana@example.com',
);
const _always = FiscalConfig(mode: FiscalMode.always, hasPosResolution: true);
const _expired = ValidationFailure('', 'FiscalResolutionExpiredError');

FiscalRequest _request({
  FiscalSource source = FiscalSource.session,
  FiscalConfig config = const FiscalConfig(mode: FiscalMode.onRequest),
  FiscalCustomer? customer = _customer,
}) => FiscalRequest(
  source: source,
  sourceId: 3,
  config: config,
  customer: customer,
);

void main() {
  final sent = <FiscalRequest>[];

  setUp(sent.clear);

  Future<FiscalNoticeController> pump(
    WidgetTester tester,
    FiscalOutcome outcome, {
    Future<FiscalOutcome> Function(FiscalRequest request)? send,
  }) async {
    final controller = FiscalNoticeController(
      outcome,
      send: (request) {
        sent.add(request);
        return send?.call(request) ??
            Future.value(FiscalIssued(request, sampleInvoice));
      },
    );
    await tester.pumpWidget(
      testApp(
        Scaffold(
          body: SingleChildScrollView(
            child: FiscalNotice(controller: controller),
          ),
        ),
      ),
    );
    return controller;
  }

  final retry = find.byKey(const Key('fiscal_retry'));

  testWidgets('Success: an issued or not applicable outcome shows nothing', (
    tester,
  ) async {
    await pump(tester, FiscalIssued(_request(), sampleInvoice));
    expect(find.byType(Text), findsNothing);

    await pump(tester, const FiscalNotApplicable());
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('Failure: says the payment is saved, why and what to do', (
    tester,
  ) async {
    await pump(tester, FiscalNotIssued.of(_request(), _expired));

    expect(
      find.text('El cobro está guardado. La factura electrónica no se emitió.'),
      findsOneWidget,
    );
    expect(find.text('La resolución de numeración venció'), findsOneWidget);
    expect(find.textContaining('Historial'), findsOneWidget);
    expect(
      find.textContaining('NIT 900123456 · Ana SAS · ana@example.com'),
      findsOneWidget,
    );
    expect(find.textContaining('10 minutos'), findsNothing);
    expect(retry, findsOneWidget);
  });

  testWidgets('Security: a lost answer never claims it was not issued', (
    tester,
  ) async {
    await pump(
      tester,
      FiscalNotIssued.of(_request(), const NetworkFailure('timeout')),
    );

    expect(find.textContaining('No pudimos confirmar'), findsOneWidget);
    expect(find.textContaining('no se emitió'), findsNothing);
  });

  testWidgets('Failure: "always" warns about the document without the data', (
    tester,
  ) async {
    await pump(tester, FiscalNotIssued.of(_request(config: _always), _expired));

    expect(find.textContaining('Unos 10 minutos después'), findsOneWidget);
  });

  testWidgets('Failure: a pass payment is not sent to the history', (
    tester,
  ) async {
    await pump(
      tester,
      FiscalNotIssued.of(_request(source: FiscalSource.passPayment), _expired),
    );

    expect(find.textContaining('Si cierras este aviso'), findsOneWidget);
    expect(find.textContaining('Historial'), findsNothing);
  });

  testWidgets('Failure: a queued payment waits for the sync', (tester) async {
    await pump(
      tester,
      FiscalNotIssued(
        _request(),
        const NetworkFailure(),
        FiscalFailureKind.paymentQueued,
      ),
    );

    expect(
      find.textContaining('Cuando el cobro se sincronice'),
      findsOneWidget,
    );
    expect(retry, findsNothing);
  });

  testWidgets('Failure: a sale without document offers no way forward', (
    tester,
  ) async {
    await pump(
      tester,
      FiscalNotIssued.of(
        _request(config: _always),
        const ValidationFailure('', 'FiscalSourceNotBillableError'),
      ),
    );

    expect(find.text('Esta venta no se puede facturar'), findsOneWidget);
    expect(find.textContaining('Historial'), findsNothing);
    expect(find.textContaining('10 minutos'), findsNothing);
    expect(retry, findsNothing);
  });

  testWidgets('Failure: a document without the customer data is told', (
    tester,
  ) async {
    await pump(tester, FiscalIssued(_request(), sampleSummary));

    expect(
      find.textContaining('SETP7 salió sin los datos del cliente'),
      findsOneWidget,
    );
    expect(find.textContaining('nota crédito'), findsOneWidget);
    expect(find.textContaining('900123456'), findsOneWidget);
    expect(retry, findsNothing);
  });

  testWidgets('Success: a retry sends the same data and shows the number', (
    tester,
  ) async {
    await pump(tester, FiscalNotIssued.of(_request(), _expired));

    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(sent, [_request()]);
    expect(find.text('Documento creado: FE8'), findsOneWidget);
    expect(retry, findsNothing);
  });

  testWidgets('Security: a double tap sends one request', (tester) async {
    final answer = Completer<FiscalOutcome>();
    final controller = await pump(
      tester,
      FiscalNotIssued.of(_request(), _expired),
      send: (_) => answer.future,
    );

    unawaited(controller.retry());
    unawaited(controller.retry());
    await tester.pump();

    expect(sent, hasLength(1));
    expect(find.textContaining('Enviando de nuevo'), findsOneWidget);
    expect(tester.widget<FilledButton>(retry).onPressed, isNull);

    answer.complete(FiscalNotIssued.of(_request(), _expired));
    await tester.pumpAndSettle();
    expect(find.textContaining('no se emitió'), findsOneWidget);
    expect(tester.widget<FilledButton>(retry).onPressed, isNotNull);
  });

  testWidgets('A11y: fits 360 dp at 1.6x', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await pump(tester, FiscalNotIssued.of(_request(config: _always), _expired));

    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  });
}
