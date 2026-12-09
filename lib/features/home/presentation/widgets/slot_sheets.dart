import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../check_out/domain/entities/slot_board.dart';
import '../../../reservations/domain/repositories/reservation_repository.dart';
import '../../application/dashboard_cubit.dart';
import 'hold_sheet.dart';
import 'session_sheet.dart';

Future<void> showSessionSheet(
  BuildContext context,
  SlotSession session, {
  String? spotCode,
}) async {
  final cubit = context.read<DashboardCubit>();
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) =>
        SessionSheet(session: session, cubit: cubit, spotCode: spotCode),
  );
}

Future<void> showHoldSheet(
  BuildContext context,
  SlotHold hold,
  ReservationRepository? reservations,
) async {
  final cubit = context.read<DashboardCubit>();
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) =>
        HoldSheet(hold: hold, cubit: cubit, reservations: reservations),
  );
}
