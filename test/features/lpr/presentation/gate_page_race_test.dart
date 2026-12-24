import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/lpr/application/lpr_inbox_cubit.dart';
import 'package:parking_management/features/lpr/domain/commands/confirm_lpr_entry.dart';
import 'package:parking_management/features/lpr/presentation/gate_page.dart';

import '../../../helpers/fake_lpr_repository.dart';
import '../../../helpers/test_app.dart';

void main() {
  testWidgets('Failure: background polls never repeat an error message', (
    tester,
  ) async {
    final cubit = LprInboxCubit(
      FakeLprRepository()..confirmError = const NetworkFailure('offline'),
    );
    addTearDown(cubit.close);
    await tester.pumpWidget(
      testApp(BlocProvider.value(value: cubit, child: const GatePage())),
    );
    await tester.pumpAndSettle();
    await cubit.confirm(const ConfirmLprEntry(eventId: 1));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await tester.pump(LprInboxCubit.pollInterval);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SnackBar), findsNothing);
    cubit.stopPolling();
  });
}
