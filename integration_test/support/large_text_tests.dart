import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:parking_management/app/shell/app_shell.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/core/widgets/plate_input_field.dart';
import 'package:parking_management/core/widgets/section_header.dart';
import 'package:parking_management/features/monthly_passes/presentation/monthly_passes_page.dart';

import 'fake_parking_backend.dart';
import 'fake_supabase_client.dart';
import 'operator_robot.dart';
import 'screen_audit.dart';
import 'workflow_harness.dart';

/// The screens of a shift on a small phone and on a desktop, with the text
/// sizes of the system settings.
void largeTextTests(IntegrationTestWidgetsFlutterBinding binding) {
  for (final size in const [Size(360, 640), Size(1280, 900)]) {
    for (final scale in const [1.0, 1.5, 2.0]) {
      final name = '${size.width.toInt()}x${size.height.toInt()} at $scale';
      testWidgets('the operator screens fit: $name', (tester) async {
        await binding.setSurfaceSize(size);
        // The surface alone leaves `MediaQuery` with the size of the window.
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = size;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = await WorkflowHarness.start(tester);
        addTearDown(app.stop);
        final audit = ScreenAudit(tester)..start();
        try {
          await _ShiftTour(app, OperatorRobot(tester), audit).run();
        } finally {
          audit.stop();
          // Also when the tour itself stops half way.
          audit.problems.forEach(debugPrint);
        }
        expect(audit.problems, isEmpty);
      });
    }
  }
}

class _ShiftTour {
  _ShiftTour(this.app, this.robot, this.audit);

  final WorkflowHarness app;
  final OperatorRobot robot;
  final ScreenAudit audit;

  FakeParkingBackend get _server => app.backend;

  Future<void> run() async {
    _server
      ..seedUnpaidPass('MES001', amount: 1200000)
      ..seedNotice();
    final session = _server.seedCarInside(
      'ABC123',
      ago: const Duration(hours: 27),
    );
    await _signIn();
    await _open('/');
    await _shift();
    await _checkIn();
    await _checkOut(session);
    await _open('/notifications');
    await _passes();
  }

  Future<void> _signIn() async {
    await audit.check('login');
    await _fill(robot.l10n.loginUsername, adminLuis.username);
    await _fill(robot.l10n.loginPin, FakeSupabaseClient.pin);
    await robot.press(robot.l10n.loginSubmit);
    await robot.see(find.byType(AppShell));
  }

  /// Fields are often below the fold here.
  Future<void> _fill(Object field, String text) async {
    await robot.scrollTo(
      field is String ? find.widgetWithText(TextField, field) : field,
    );
    await robot.type(field, text);
  }

  /// Not through the menu, which depends on the size of the screen.
  Future<void> _go(String path) async {
    GoRouter.of(robot.tester.element(find.byType(Scaffold).last)).go(path);
    await app.settle();
  }

  Future<void> _open(String path) async {
    await _go(path);
    await audit.check(path);
  }

  Future<void> _shift() async {
    await _open('/shift');
    _server.write('open_shift', {'p_opening_float': 50000}, adminLuis);
    await _go('/');
    await audit.check('home with a shift');
    await _open('/shift');
    for (final action in [robot.l10n.shiftWithdraw, robot.l10n.shiftClose]) {
      await robot.press(action);
      await audit.check('shift dialog: $action');
      await _closeTop();
    }
  }

  Future<void> _checkIn() async {
    await _open('/check-in');
    await _fill(find.byType(PlateInputField), 'NEW222');
    await app.settle();
    await audit.check('check-in of a new car');
    await robot.tap(
      const ValueKey('check_in_category_${FakeParkingBackend.carCategoryId}'),
    );
    await robot.tap(const Key('check_in_submit'));
    await robot.scrollTo(robot.l10n.receiptClose);
    await audit.check('entry ticket');
    await robot.closeReceipt();
  }

  Future<void> _checkOut(int session) async {
    await _open('/check-out');
    await _reveal(find.byKey(ValueKey('check_out_charge_$session')));
    await robot.tap(ValueKey('check_out_charge_$session'));
    await robot.scrollTo(const Key('checkout_confirm'));
    await audit.check('settlement');
    await robot.scrollTo(const Key('guide_show_illustration'));
    await robot.tap(const Key('guide_show_illustration'));
    await audit.check('photo guide');
    await _closeTop();
    await _fill(const Key('checkout_cash_received'), '200000');
    app.server.garbleNextResponseOf('check_out');
    await robot.confirmCharge();
    await robot.scrollTo(const Key('check_out_lost_receipt'));
    await audit.check('lost receipt');
    await robot.tap(const Key('check_out_lost_receipt_recover'));
    await robot.see(robot.l10n.receiptDoneTitle);
    await audit.check('charge done');
    await robot.press(robot.l10n.receiptView);
    await audit.check('receipt');
    await robot.closeReceipt();
  }

  /// A lazy list builds nothing while a tall header takes the whole page.
  Future<void> _reveal(Finder row) async {
    for (var drags = 0; row.evaluate().isEmpty && drags < 10; drags++) {
      await robot.tester.dragFrom(
        const Offset(180, 400),
        const Offset(0, -150),
      );
      await app.settle();
    }
  }

  Future<void> _passes() async {
    await _open('/monthly-passes');
    _expectRoomForTheList();
    await _passFilters();
    await robot.scrollTo(robot.l10n.monthlyPassCharge);
    await robot.press(robot.l10n.monthlyPassCharge);
    await audit.check('pass payment');
    await _closeTop();
    await robot.payPendingPass(PaymentMethod.transfer);
    await robot.see(robot.l10n.passReceiptTitle.toUpperCase());
    await audit.check('pass receipt');
    await robot.closeReceipt();
    await audit.check('passes, all paid');
  }

  /// At least two fifths of the page before scrolling: with the header alone
  /// on the screen nobody can tell that there is a list.
  void _expectRoomForTheList() {
    final page = robot.tester.getRect(
      find.descendant(
        of: find.byType(MonthlyPassesPage),
        matching: find.byType(RefreshIndicator),
      ),
    );
    final list = robot.tester.getRect(find.byType(SectionHeader).first);
    final share = (page.bottom - list.top) / page.height;
    debugPrint('monthly passes: the list gets ${(share * 100).round()} %');
    expect(share, greaterThanOrEqualTo(.4));
  }

  /// Only a phone with a large text folds them.
  Future<void> _passFilters() async {
    const toggle = Key('passes_filters_toggle');
    if (find.byKey(toggle).evaluate().isEmpty) {
      return;
    }
    await robot.tap(toggle);
    await robot.scrollTo(robot.l10n.monthlyPassesOnlyActive);
    await audit.check('open pass filters');
    await robot.tap(toggle);
  }

  Future<void> _closeTop() async {
    final navigator = robot.tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.pop();
    await app.settle();
    await audit.check('after a dialog', scroll: false);
  }
}
