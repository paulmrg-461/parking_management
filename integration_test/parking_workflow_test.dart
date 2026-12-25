import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:parking_management/core/receipt/payment_method.dart';

import 'support/large_text_tests.dart';
import 'support/operator_robot.dart';
import 'support/workflow_harness.dart';

/// Operator workflows (AGENTS section 4B) on the real app: widgets, router,
/// cubits, repositories, Hive, outbox and sync. Only the network edge is fake,
/// see `support/`.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<(WorkflowHarness, OperatorRobot)> start(WidgetTester tester) async {
    await binding.setSurfaceSize(const Size(1280, 900));
    final harness = await WorkflowHarness.start(tester);
    addTearDown(harness.stop);
    return (harness, OperatorRobot(tester));
  }

  testWidgets('sign-in refuses a wrong PIN and accepts the right one', (
    tester,
  ) async {
    final (_, operator) = await start(tester);
    final l10n = operator.l10n;

    await operator.type(l10n.loginUsername, operatorAna.username);
    await operator.type(l10n.loginPin, '000000');
    await operator.press(l10n.loginSubmit);
    await operator.see(l10n.errorAuth);

    await operator.signIn(operatorAna);
    await operator.see(l10n.homeShift);
  });

  testWidgets('a full cash shift: open, entry, paid exit, reconciliation', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final l10n = operator.l10n;
    await operator.signIn(operatorAna);
    await operator.openShift('50000');
    await operator.see(r'$50.000');

    await operator.checkInNewCar('ABC123');
    await operator.see(l10n.checkInReceiptTitle.toUpperCase());
    await operator.closeReceipt();

    app.backend.letTimePass(const Duration(minutes: 90));
    await operator.startCharging(1);
    await operator.receiveCash('10000');
    await operator.see(l10n.checkoutChargeAmount(r'$6.000'));
    await operator.see(r'$4.000');
    final feedback = Stopwatch()..start();
    await operator.confirmCharge();
    await operator.see(l10n.receiptDoneTitle);
    // Reported, not asserted: a debug build with software rendering on a
    // shared runner cannot judge the 250 ms budget.
    debugPrint('Charge to receipt: ${feedback.elapsedMilliseconds} ms');
    await operator.see('TCK-CENTRO-000001');
    await operator.closeReceipt();

    await operator.goToShift();
    await operator.see(r'$56.000');
    await operator.closeShift(counted: '55000');
    await operator.see(l10n.shiftDifferenceConfirmTitle);
    await operator.confirmMismatch();
    await operator.see(l10n.shiftClosedDone);
    await operator.see('${l10n.shiftDifference} · ${l10n.shiftShortfall}');
    await operator.see(r'-$1.000');
  });

  testWidgets('an exit another booth already charged is refused', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final session = app.backend.seedCarInside(
      'ABC123',
      ago: const Duration(minutes: 30),
    );
    await operator.signIn(operatorAna);
    await operator.startCharging(session);

    app.backend.write('check_out', {'p_session_id': session}, adminLuis);
    await operator.confirmCharge();

    await operator.see(operator.l10n.errorSessionAlreadyClosed);
    expect(app.backend.committed, hasLength(1));
  });

  testWidgets('a cash pass payment needs an open shift and lands in it', (
    tester,
  ) async {
    final (app, admin) = await start(tester);
    final l10n = admin.l10n;
    app.backend.seedUnpaidPass('MES001', amount: 120000);
    await admin.signIn(adminLuis);

    await admin.goTo('/monthly-passes');
    await admin.payPendingPass();
    await admin.see(l10n.errorNoOpenShift);

    await admin.openShift('0');
    await admin.goTo('/monthly-passes');
    await admin.payPendingPass();
    await admin.see(l10n.passReceiptTitle.toUpperCase());
    await admin.see(adminLuis.username);
    await admin.closeReceipt();
    await admin.see(l10n.monthlyPassPaymentDone);
    await admin.seeNo(l10n.monthlyPassCharge);

    await admin.press(l10n.passReceiptView);
    await admin.see(l10n.passReceiptTitle.toUpperCase());
    await admin.closeReceipt();

    await admin.goToShift();
    await admin.see(r'$120.000');
    expect(app.committedRpcs, ['open_shift', 'register_pass_payment']);
  });

  testWidgets('offline entry and exit queue and sync exactly once', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final l10n = operator.l10n;
    await operator.signIn(operatorAna);
    await operator.checkInNewCar('OLD111');
    await operator.see(l10n.checkInReceiptTitle.toUpperCase());
    await operator.closeReceipt();
    app.backend.letTimePass(const Duration(minutes: 30));
    await operator.goTo('/check-out');
    await operator.see(const ValueKey('check_out_charge_1'));

    app.goOffline();
    await operator.see(l10n.offlineBanner);
    await operator.tap(const ValueKey('check_out_charge_1'));
    await operator.scrollTo(const Key('checkout_offline_hint'));
    await operator.confirmCharge();
    await operator.scrollTo(l10n.receiptQueued);
    await operator.closeReceipt();

    await operator.checkInNewCar('NEW222');
    await operator.scrollTo(l10n.checkInQueued('NEW222'));
    await operator.closeReceipt();
    await operator.see(find.byTooltip(l10n.syncPendingTooltip(2)));
    expect(app.committedRpcs, ['check_in']);

    app.goOnline();
    await operator.seeSynced();
    await operator.goTo('/check-out');
    await operator.see('NEW222');
    await operator.seeNo('OLD111');
    expect(app.committedRpcs, ['check_in', 'check_out', 'check_in']);
    expect(app.backend.replayed, isEmpty);
  });

  testWidgets('a queued entry whose answer is lost is not registered twice', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final l10n = operator.l10n;
    await operator.signIn(operatorAna);
    await app.settle();
    // No new plate was looked up before: the form works from the cache.
    app.goOffline();
    await operator.checkInNewCar('NEW222');
    await operator.scrollTo(l10n.checkInQueued('NEW222'));
    await operator.closeReceipt();

    app.server.loseNextResponseOf('check_in');
    app.goOnline();
    await operator.waitUntil(
      () => app.backend.committed.length == 1,
      'the server to commit the entry',
    );
    await operator.see(find.byTooltip(l10n.syncPendingTooltip(1)));

    app
      ..goOffline()
      ..goOnline();
    await operator.seeSynced();
    expect(app.backend.sessions, hasLength(1));
    expect(app.backend.replayed, hasLength(1));
  });

  testWidgets('a charge whose answer is lost settles by itself, once', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final session = app.backend.seedCarInside(
      'ABC123',
      ago: const Duration(minutes: 30),
    );
    await operator.signIn(operatorAna);
    await operator.openShift('0');
    await operator.startCharging(session);
    app.server.loseNextResponseOf('check_out');
    await operator.confirmCharge();
    await operator.scrollTo(operator.l10n.receiptQueued);
    await operator.closeReceipt();
    await operator.seeSynced();

    await operator.goToShift();
    await operator.see(r'$3.000');
    expect(app.committedRpcs, ['open_shift', 'check_out']);
    expect(app.backend.replayed, hasLength(1));
  });

  testWidgets('retrying a charge that did commit shows its receipt', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final session = app.backend.seedCarInside(
      'ABC123',
      ago: const Duration(minutes: 30),
    );
    await operator.signIn(operatorAna);
    await operator.openShift('0');
    await operator.startCharging(session);
    await operator.receiveCash('10000');
    app.server.garbleNextResponseOf('check_out');
    await operator.confirmCharge();
    await operator.see(find.byType(SnackBar));
    expect(app.committedRpcs, ['open_shift', 'check_out']);

    // Nothing left to settle: the receipt comes with what was really paid.
    await operator.tap(ValueKey('check_out_charge_$session'));
    await operator.see(operator.l10n.receiptDoneTitle);
    await operator.scrollTo('TCK-CENTRO-000001');
    await operator.press(operator.l10n.receiptView);
    await operator.scrollTo(r'$7.000');
    await operator.closeReceipt();

    await operator.goToShift();
    await operator.see(r'$3.000');
    expect(app.committedRpcs, ['open_shift', 'check_out']);
    expect(app.backend.replayed, hasLength(1));
  });

  /// The server charges, a proxy hides the answer and nobody saw a receipt.
  Future<(WorkflowHarness, OperatorRobot)> loseCharge(
    WidgetTester tester,
  ) async {
    final (app, operator) = await start(tester);
    final session = app.backend.seedCarInside(
      'ABC123',
      ago: const Duration(minutes: 30),
    );
    await operator.signIn(operatorAna);
    await operator.startCharging(session);
    await operator.receiveCash('10000');
    app.server.garbleNextResponseOf('check_out');
    await operator.confirmCharge();
    await operator.see(find.byType(SnackBar));
    return (app, operator);
  }

  Future<void> recoverReceipt(OperatorRobot operator) async {
    await operator.see(operator.l10n.checkOutLostTitle('ABC123'));
    await operator.tap(const Key('check_out_lost_receipt_recover'));
    await operator.see(operator.l10n.receiptDoneTitle);
    await operator.scrollTo('TCK-CENTRO-000001');
    await operator.press(operator.l10n.receiptView);
    await operator.scrollTo(r'$7.000');
    await operator.closeReceipt();
    await operator.seeNo(const Key('check_out_lost_receipt'));
  }

  testWidgets('a lost receipt is recovered after leaving the page', (
    tester,
  ) async {
    final (app, operator) = await loseCharge(tester);
    await operator.goTo('/check-in');
    await operator.goTo('/check-out');
    await recoverReceipt(operator);

    expect(app.committedRpcs, ['check_out']);
    expect(app.backend.replayed, hasLength(1));
  });

  testWidgets('a lost receipt is recovered after restarting the app', (
    tester,
  ) async {
    final (app, operator) = await loseCharge(tester);
    await app.restart();
    await operator.goTo('/check-out');
    await recoverReceipt(operator);

    expect(app.committedRpcs, ['check_out']);
    expect(app.backend.replayed, hasLength(1));

    // Solved for good: another start has nothing to offer.
    await app.restart();
    await operator.goTo('/check-out');
    await operator.see(operator.l10n.checkOutTitle);
    await app.settle();
    await operator.seeNo(const Key('check_out_lost_receipt'));
  });

  testWidgets('a lost receipt is never offered to the next user', (
    tester,
  ) async {
    final (app, operator) = await loseCharge(tester);
    await operator.signOut();
    await operator.signIn(adminLuis);
    await operator.goTo('/check-out');
    await operator.see(operator.l10n.checkOutTitle);
    await app.settle();

    await operator.seeNo(const Key('check_out_lost_receipt'));
    expect(app.backend.replayed, isEmpty);
  });

  testWidgets('an entry that was saved is told when retried with changes', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final l10n = operator.l10n;
    await operator.signIn(operatorAna);
    app.server.garbleNextResponseOf('check_in');
    await operator.checkInNewCar('NEW222');
    await operator.see(find.byType(SnackBar));

    await operator.tap(const Key('check_in_left_keys'));
    await operator.tap(const Key('check_in_submit'));
    await operator.see(l10n.checkInStoredTitle('NEW222'));
    await operator.see(l10n.checkInStoredKeys(l10n.cfNo));
    await operator.see(l10n.alreadyStoredChangesLost);
    await operator.press(l10n.checkInStoredOpen);
    await operator.closeReceipt();

    expect(app.committedRpcs, ['check_in']);
    expect(app.backend.sessions.single['left_keys'], isFalse);
  });

  testWidgets('a pass payment that was saved is told, with its method', (
    tester,
  ) async {
    final (app, admin) = await start(tester);
    final l10n = admin.l10n;
    app.backend.seedUnpaidPass('MES001', amount: 120000);
    await admin.signIn(adminLuis);
    await admin.goTo('/monthly-passes');
    app.server.garbleNextResponseOf('register_pass_payment');
    await admin.payPendingPass(PaymentMethod.transfer);
    await admin.see(find.byType(SnackBar));

    await admin.payPendingPass(PaymentMethod.card);
    await admin.see(l10n.passPaymentStoredTitle);
    await admin.see(
      l10n.passPaymentStoredBody(
        r'$120.000',
        PaymentMethod.transfer.label(l10n),
      ),
    );
    await admin.press(l10n.passReceiptView);
    await admin.see(l10n.passReceiptTitle.toUpperCase());
    await admin.see(PaymentMethod.transfer.label(l10n));
    await admin.closeReceipt();
    await admin.seeNo(l10n.monthlyPassCharge);

    expect(app.committedRpcs, ['register_pass_payment']);
  });

  testWidgets('cash actions are blocked while offline', (tester) async {
    final (app, admin) = await start(tester);
    final l10n = admin.l10n;
    app.backend.seedUnpaidPass('MES001', amount: 120000);
    await admin.signIn(adminLuis);
    await admin.goToShift();
    app.goOffline();
    await admin.see(l10n.shiftOffline);
    admin.expectDisabled(l10n.shiftOpen);

    app.goOnline();
    await admin.openShift('0');
    await admin.goTo('/monthly-passes');
    await admin.see(l10n.monthlyPassCharge);
    app.goOffline();
    await admin.see(l10n.offlineBanner);
    admin.expectDisabled(l10n.monthlyPassCharge);
    await admin.goToShift();
    await admin.see(l10n.shiftOffline);
    admin
      ..expectDisabled(l10n.shiftWithdraw)
      ..expectDisabled(l10n.shiftDeposit)
      ..expectDisabled(l10n.shiftClose);
    expect(app.committedRpcs, ['open_shift']);
  });

  testWidgets('a withdrawal cannot leave the shift without cash', (
    tester,
  ) async {
    final (app, operator) = await start(tester);
    final l10n = operator.l10n;
    await operator.signIn(operatorAna);
    await operator.openShift('50000');
    await operator.see(r'$50.000');

    // The same person took cash out on another device: this page is old.
    app.backend.write('add_cash_movement', {
      'p_type': 'withdrawal',
      'p_amount': 40000,
    }, operatorAna);
    await operator.withdraw('20000');
    await operator.see(l10n.errorWithdrawalExceedsCash(r'$10.000'));
    await operator.see(r'$10.000');

    await operator.withdraw('10000');
    await operator.see(l10n.shiftMovementDone);
    expect(app.committedRpcs, [
      'open_shift',
      'add_cash_movement',
      'add_cash_movement',
    ]);
  });

  testWidgets('only an admin closes a stay as exempt', (tester) async {
    final (app, operator) = await start(tester);
    final l10n = operator.l10n;
    const stay = Duration(minutes: 30);
    final session = app.backend.seedCarInside('ABC123', ago: stay);
    await operator.signIn(operatorAna);
    await operator.startCharging(session);
    await operator.scrollTo(l10n.checkoutAdminOnlyNoPass);
    await operator.tap(l10n.paymentExempt);
    await operator.confirmCharge();
    await operator.see(l10n.receiptDoneTitle);

    expect(app.backend.sessions.single['payment_method'], 'cash');
  });

  testWidgets('an admin still closes a stay as exempt', (tester) async {
    final (app, admin) = await start(tester);
    final l10n = admin.l10n;
    const stay = Duration(minutes: 30);
    final session = app.backend.seedCarInside('ABC123', ago: stay);
    await admin.signIn(adminLuis);
    await admin.startCharging(session);
    await admin.seeNo(const Key('checkout_admin_only_hint'));
    await admin.tap(l10n.paymentExempt);
    await admin.confirmCharge();
    await admin.see(l10n.receiptDoneTitle);

    expect(app.backend.sessions.single['payment_method'], 'exempt');
  });

  testWidgets('an operator cannot reach an admin page', (tester) async {
    final (app, operator) = await start(tester);
    app.backend.seedUnpaidPass('MES001', amount: 120000);
    await operator.signIn(operatorAna);
    await operator.see(operator.l10n.homeShift);
    expect(
      find.byKey(const ValueKey('sidebar_item_/monthly-passes')),
      findsNothing,
    );

    await operator.goTo('/check-out');
    await operator.see(operator.l10n.checkOutTitle);
    GoRouter.of(tester.element(find.byType(Scaffold).last))
        .go('/monthly-passes');
    await operator.see(operator.l10n.homeShift);
    expect(find.text(operator.l10n.monthlyPassCharge), findsNothing);
  });

  largeTextTests(binding);
}
