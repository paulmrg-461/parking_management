import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../check_out/domain/entities/slot_board.dart';
import '../../../reservations/application/spot_holds_cubit.dart';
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

Future<void> showHoldSheet(BuildContext context, SlotHold hold) async {
  final cubit = context.read<DashboardCubit>();
  SpotHoldsCubit? holds;
  try {
    holds = context.read<SpotHoldsCubit>();
  } on ProviderNotFoundException {
    // Isolated tests without the cubit: the sheet opens read-only.
    holds = null;
  }
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => HoldSheet(hold: hold, cubit: cubit, holds: holds),
  );
}
