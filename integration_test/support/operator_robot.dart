import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/app/shell/app_shell.dart';
import 'package:parking_management/app/shell/app_sidebar.dart';
import 'package:parking_management/core/l10n/l10n.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/core/widgets/plate_input_field.dart';
import 'package:parking_management/core/widgets/sync_badge.dart';

import 'fake_parking_backend.dart';
import 'fake_supabase_client.dart';

/// Acts on the app the way the person at the booth does: by the text and
/// controls on screen. Every wait polls a condition; nothing sleeps for a
/// fixed time.
class OperatorRobot {
  OperatorRobot(this.tester);

  static const _patience = Duration(seconds: 10);
  static const _frame = Duration(milliseconds: 16);

  final WidgetTester tester;
  final l10n = lookupAppLocalizations(defaultLocale);

  // ---- Waiting -------------------------------------------------------------

  Future<void> see(Object target) => waitUntil(
    () => _finder(target).hitTestable().evaluate().isNotEmpty,
    'to see $target',
  );

  /// [see] for something that may be below the fold of its page or dialog.
  Future<void> scrollTo(Object target) async {
    final finder = _finder(target);
    await waitUntil(() => finder.evaluate().isNotEmpty, 'to find $target');
    await tester.ensureVisible(finder.first);
    await see(finder);
  }

  Future<void> seeNo(Object target) =>
      waitUntil(() => _finder(target).evaluate().isEmpty, 'not to see $target');

  Future<void> waitUntil(bool Function() met, String expectation) async {
    final watch = Stopwatch()..start();
    while (!met()) {
      if (watch.elapsed > _patience) {
        fail('Expected $expectation. On screen: ${_visibleTexts()}');
      }
      await tester.pump(_frame);
    }
  }

  static Finder _finder(Object target) => switch (target) {
    final Finder finder => finder,
    final Key key => find.byKey(key),
    _ => find.text('$target'),
  };

  /// Labels plus what the fields hold (in brackets), for the failure message.
  String _visibleTexts() => [
    for (final element in find.byType(Text).evaluate())
      ?(element.widget as Text).data,
    for (final element in find.byType(EditableText).evaluate())
      '[${(element.widget as EditableText).controller.text}]',
  ].join(' | ');

  // ---- Gestures ------------------------------------------------------------

  Future<void> tap(Object target) async {
    await scrollTo(target);
    await tester.tap(_finder(target).hitTestable().first);
    await tester.pump();
  }

  /// A page that is animating out still has its fields: wait for one. The tap
  /// focuses it again after a click elsewhere, which `enterText` does not.
  Future<void> type(Object field, String text) async {
    final input = switch (field) {
      final String label => find.widgetWithText(TextField, label),
      _ => _finder(field),
    }.hitTestable();
    await waitUntil(
      () => input.evaluate().length == 1,
      'to see the field $field',
    );
    await tester.tap(input);
    await tester.enterText(input, text);
    await tester.pump();
  }

  /// Taps the button carrying [label]; waits until it is enabled.
  Future<void> press(String label) => tap(_enabledButton(label));

  Finder _enabledButton(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (widget) => widget is ButtonStyleButton && widget.enabled,
    ),
  );

  void expectDisabled(String label) {
    expect(find.text(label), findsWidgets);
    expect(_enabledButton(label), findsNothing);
  }

  // ---- Workflows -----------------------------------------------------------

  Future<void> signIn(Staff account) async {
    await type(l10n.loginUsername, account.username);
    await type(l10n.loginPin, FakeSupabaseClient.pin);
    await press(l10n.loginSubmit);
    await see(ValueKey('sidebar_item_/check-in'));
  }

  Future<void> signOut() async {
    await tap(find.byTooltip(l10n.actionLogout));
    await see(l10n.loginSubmit);
    // Faster than any person: the page that is leaving still has the shell.
    await seeNo(find.byType(AppShell));
  }

  Future<void> goTo(String path) async {
    final item = find.byKey(ValueKey('sidebar_item_$path'));
    if (item.evaluate().isEmpty) {
      await _scrollSidebarBackTo(item);
    }
    await tap(item);
  }

  /// The sidebar builds lazily: after an admin page its first items are gone.
  Future<void> _scrollSidebarBackTo(Finder item) => tester.dragUntilVisible(
    item,
    find
        .descendant(
          of: find.byType(AppSidebar),
          matching: find.byType(Scrollable),
        )
        .first,
    const Offset(0, 300),
  );

  Future<void> goToShift() async {
    await goTo('/');
    await tap(l10n.homeShift);
    await see(l10n.shiftTitle);
  }

  Future<void> openShift(String openingFloat) async {
    await goToShift();
    await type(l10n.shiftOpeningFloat, openingFloat);
    await press(l10n.shiftOpen);
    await see(l10n.shiftOpenedDone);
  }

  Future<void> withdraw(String amount) async {
    await press(l10n.shiftWithdraw);
    await type(l10n.fieldAmount, amount);
    await type(l10n.shiftReason, 'Banco');
    await press(l10n.actionConfirm);
  }

  Future<void> checkInNewCar(String plate) async {
    await goTo('/check-in');
    await type(find.byType(PlateInputField), plate);
    await tap(
      const ValueKey('check_in_category_${FakeParkingBackend.carCategoryId}'),
    );
    await tap(const Key('check_in_submit'));
  }

  Future<void> startCharging(int sessionId) async {
    await goTo('/check-out');
    await tap(ValueKey('check_out_charge_$sessionId'));
    await see(const Key('checkout_confirm'));
  }

  Future<void> receiveCash(String amount) =>
      type(const Key('checkout_cash_received'), amount);

  /// A settlement that is still animating out keeps its button: a tap on it
  /// would close the new dialog instead of charging.
  Future<void> confirmCharge() async {
    final button = find.byKey(const Key('checkout_confirm'));
    await waitUntil(
      () => button.evaluate().length == 1,
      'to see one settlement',
    );
    await tap(button);
  }

  /// The sync badge only exists while something is waiting.
  Future<void> seeSynced() => seeNo(
    find.descendant(
      of: find.byType(SyncBadge),
      matching: find.byType(IconButton),
    ),
  );

  Future<void> closeReceipt() async {
    await press(l10n.receiptClose);
    await seeNo(find.byType(Dialog));
  }

  /// Leaves a non-zero difference waiting in the mismatch confirmation.
  Future<void> closeShift({required String counted}) async {
    await press(l10n.shiftClose);
    await type(l10n.shiftCountedCash, counted);
    await press(l10n.actionConfirm);
  }

  Future<void> confirmMismatch() => tap(
    find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text(l10n.shiftClose),
    ),
  );

  Future<void> payPendingPass([
    PaymentMethod method = PaymentMethod.cash,
  ]) async {
    await press(l10n.monthlyPassCharge);
    await see(l10n.paymentMethodTitle);
    await tap(find.widgetWithText(ListTile, method.label(l10n)));
    await press(l10n.actionConfirm);
  }
}
