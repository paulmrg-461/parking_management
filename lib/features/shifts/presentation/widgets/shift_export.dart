import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/receipt/pdf_share.dart';
import '../../../lots/application/lots_cubit.dart';
import '../../domain/entities/shift_summary.dart';
import '../shift_pdf.dart';

String? _activeLotName(BuildContext context) {
  try {
    final state = context.read<LotsCubit>().state;
    if (state is LotsLoaded) {
      return state.active?.name;
    }
  } on ProviderNotFoundException {
    // Isolated tests do not provide the lot cubit.
  }
  return null;
}

Future<void> exportShiftPdf(BuildContext context, ShiftSummary shift) async {
  final bytes = await buildShiftPdf(
    l10n: context.l10n,
    shift: shift,
    lotName: _activeLotName(context),
  );
  if (!context.mounted) {
    return;
  }
  await sharePdfBytes(
    context,
    bytes: bytes,
    filename: pdfFileName('turno-${shift.id}', shift.openedAt),
  );
}
