import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/core/sync/write_attempt.dart';
import 'package:parking_management/features/check_out/application/check_out_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_flow_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_follow_up.dart';
import 'package:parking_management/features/check_out/application/check_out_vehicle.dart';
import 'package:parking_management/features/check_out/application/desk_options_service.dart';
import 'package:parking_management/features/check_out/application/lost_receipts_cubit.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_receipt.dart';
import 'package:parking_management/features/check_out/domain/entities/held_charge.dart';
import 'package:parking_management/features/check_out/domain/entities/submitted_charge.dart';
import 'package:parking_management/features/check_out/presentation/widgets/lost_receipt_banner.dart';

import '../../../helpers/fake_check_out_repository.dart';
import '../../../helpers/fake_held_charge_store.dart';
import '../../../helpers/test_app.dart';

class _Repository extends FakeCheckOutRepository {
  final asked = <SubmittedCharge>[];
  bool closed = true;

  @override
  Future<CheckOutPreview> preview(int sessionId) => closed
      ? throw const ValidationFailure('closed', 'SessionAlreadyClosedError')
      : super.preview(sessionId);

  @override
  Future<CheckOutReceipt> storedReceipt(SubmittedCharge charge) async {
    asked.add(charge);
    return CheckOutReceipt(
      id: charge.sessionId,
      plate: 'ABC123',
      entryTime: DateTime.utc(2026),
      exitTime: DateTime.utc(2026, 1, 1, 2),
      amountCharged: 5000,
      ticketNumber: 'TCK-7',
      paymentMethod: 'cash',
    );
  }
}

void main() {
  late _Repository repository;
  late CheckOutCubit sessions;
  late LostReceiptsCubit lost;

  Future<void> pumpBanner(WidgetTester tester, {int activeLot = 1}) async {
    final store = FakeHeldChargeStore();
    await store.save(
      HeldCharge(
        plate: 'ABC123',
        since: DateTime.utc(2026),
        charge: const SubmittedCharge(
          sessionId: 7,
          attempt: WriteAttempt(clientRef: 'k', lotId: 1),
          paymentMethod: 'cash',
        ),
      ),
    );
    sessions = CheckOutCubit(CheckOutVehicle(repository), repository);
    final desk = DeskOptionsService();
    final flow = CheckOutFlowCubit(
      sessions: sessions,
      desk: desk,
      followUp: CheckOutFollowUp(desk: desk),
      activeLot: () => activeLot,
      heldCharges: store,
    );
    lost = LostReceiptsCubit(flow);
    addTearDown(sessions.close);
    addTearDown(flow.close);
    addTearDown(lost.close);
    await tester.pumpWidget(
      testApp(
        MultiBlocProvider(
          providers: [
            BlocProvider.value(value: flow),
            BlocProvider.value(value: lost),
          ],
          child: const Scaffold(body: LostReceiptBanner()),
        ),
      ),
    );
    await lost.load();
    await tester.pumpAndSettle();
  }

  setUp(() => repository = _Repository());

  testWidgets('Success: it names the plate and asks for the receipt', (
    tester,
  ) async {
    await pumpBanner(tester);
    expect(find.text('Revisa el cobro de ABC123'), findsOneWidget);
    expect(repository.asked, isEmpty);

    await tester.tap(find.text('Recuperar recibo'));
    await tester.pumpAndSettle();
    await lost.load();
    await tester.pumpAndSettle();

    expect(sessions.state.submission, isA<SubmissionSucceeded>());
    expect(repository.asked.single.attempt.clientRef, 'k');
    expect(find.text('Revisa el cobro de ABC123'), findsNothing);
  });

  testWidgets('Failure: a stay that is still open shows nothing', (
    tester,
  ) async {
    repository.closed = false;

    await pumpBanner(tester);

    expect(find.byKey(const Key('check_out_lost_receipt')), findsNothing);
  });

  testWidgets('Security: another lot shows nothing', (tester) async {
    await pumpBanner(tester, activeLot: 2);

    expect(find.byKey(const Key('check_out_lost_receipt')), findsNothing);
  });
}
