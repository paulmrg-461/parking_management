import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/barrier/application/barrier_cubit.dart';
import 'package:parking_management/features/barrier/domain/commands/open_barrier_request.dart';
import 'package:parking_management/features/barrier/domain/entities/barrier_command.dart';
import 'package:parking_management/features/barrier/presentation/barrier_page.dart';

import '../../../helpers/fake_barrier_repository.dart';
import '../../../helpers/test_app.dart';

const _request = OpenBarrierRequest(deviceId: 1, reason: 'Cliente sin ticket');

void main() {
  testWidgets('Failure: tracking polls never repeat an error message', (
    tester,
  ) async {
    final repository = FakeBarrierRepository()
      ..pollStatuses = const [BarrierCommandStatus.queued];
    final cubit = BarrierCubit(repository);
    await tester.pumpWidget(
      testApp(
        BlocProvider.value(
          value: cubit,
          child: const BarrierPage(isAdmin: false),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await cubit.openManually(_request);
    repository.openError = const NetworkFailure('offline');
    await cubit.openManually(_request);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SnackBar), findsOneWidget);

    for (var second = 0; second < 8; second++) {
      await tester.pump(const Duration(seconds: 1));
    }

    expect(cubit.isTracking, isTrue);
    expect(find.byType(SnackBar), findsNothing);
    await cubit.close();
  });
}
