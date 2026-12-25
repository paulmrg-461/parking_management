import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/notice_banner.dart';
import '../../application/check_out_flow_cubit.dart';
import '../../application/lost_receipts_cubit.dart';

/// Offers the receipt of a stay that was charged from here and closed without
/// an answer. One at a time: the next one shows once this is solved.
class LostReceiptBanner extends StatelessWidget {
  const LostReceiptBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final lost = context.watch<LostReceiptsCubit>().state.firstOrNull;
    if (lost == null) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.sm),
      child: NoticeBanner(
        key: const Key('check_out_lost_receipt'),
        title: l10n.checkOutLostTitle(lost.plate),
        lines: [l10n.checkOutLostBody],
        action: FilledButton.tonalIcon(
          key: const Key('check_out_lost_receipt_recover'),
          onPressed: () =>
              unawaited(context.read<CheckOutFlowCubit>().recover(lost)),
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text(l10n.checkOutLostAction),
        ),
      ),
    );
  }
}
