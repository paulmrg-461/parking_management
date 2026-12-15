import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/receipt/payment_method.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../application/check_out_cubit.dart';
import '../../domain/entities/open_session.dart';
import '../../../evidence/application/evidence_link_resolver.dart';
import '../../../receipt_printing/application/receipt_printing.dart';
import 'check_out_helpers.dart';
import 'evidence_launcher.dart';
import 'session_tile.dart';

/// Rebuilds only when what it renders changes (not on submission status).
class SessionsList extends StatelessWidget {
  const SessionsList({
    super.key,
    required this.rememberedMethod,
    required this.onMethodChosen,
    required this.onCheckOut,
    required this.canReprint,
    this.openingSessionId,
    this.onOpenEvidence,
    this.evidenceLinks,
    this.receiptPrinting,
  });

  final PaymentMethod? rememberedMethod;
  final ValueChanged<PaymentMethod> onMethodChosen;
  final bool canReprint;
  final EvidenceLauncher? onOpenEvidence;
  final EvidenceLinkResolver? evidenceLinks;
  final ReceiptPrinting? receiptPrinting;
  final int? openingSessionId;
  final Future<void> Function(
    BuildContext context,
    OpenSession session,
    String plate,
  )
  onCheckOut;

  static const _loadMoreThreshold = 200.0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CheckOutCubit, CheckOutState>(
      buildWhen: (previous, current) =>
          previous is! CheckOutLoaded ||
          current is! CheckOutLoaded ||
          previous.visible != current.visible ||
          previous.hasMore != current.hasMore ||
          previous.loadingMore != current.loadingMore,
      builder: (context, state) => switch (state) {
        CheckOutInitial() || CheckOutLoading() => const SkeletonList(),
        CheckOutFailure(:final message, :final failure) => ErrorState(
          message: context.l10n.errorText(message, failure),
          onRetry: () =>
              unawaited(context.read<CheckOutCubit>().loadOpenSessions()),
        ),
        final CheckOutLoaded loaded => _buildList(context, loaded),
      },
    );
  }

  Widget _buildList(BuildContext context, CheckOutLoaded state) {
    if (state.visible.isEmpty) {
      final query = state.query;
      return EmptyState(
        title: query.isEmpty ? context.l10n.checkOutEmptyTitle : null,
        message: query.isEmpty
            ? context.l10n.checkOutEmptyHint
            : context.l10n.checkOutNoMatch(query),
        icon: query.isEmpty ? Icons.local_parking_outlined : Icons.search_off,
        action: query.isEmpty
            ? FilledButton.tonalIcon(
                onPressed: () => context.go('/check-in'),
                icon: const Icon(Icons.login),
                label: Text(context.l10n.checkOutGoToCheckIn),
              )
            : TextButton.icon(
                onPressed: () {
                  context.read<CheckOutCubit>().search('');
                  resetActiveSearchField();
                },
                icon: const Icon(Icons.clear),
                label: Text(context.l10n.checkOutClearSearch),
              ),
      );
    }
    final showFooter = state.hasMore;
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (showFooter &&
            notification.metrics.extentAfter < _loadMoreThreshold) {
          unawaited(context.read<CheckOutCubit>().loadMore());
        }
        return false;
      },
      child: ListView.builder(
        itemCount: state.visible.length + (showFooter ? 1 : 0),
        itemBuilder: (context, index) => index == state.visible.length
            ? LoadMoreTile(loading: state.loadingMore)
            : _tileFor(context, state.visible[index]),
      ),
    );
  }

  Widget _tileFor(BuildContext context, OpenSession session) {
    final plate = plateOfSession(context, session);
    return SessionTile(
      session: session,
      plate: plate,
      canReprint: canReprint,
      busy: session.id == openingSessionId,
      onOpenEvidence: onOpenEvidence,
      evidenceLinks: evidenceLinks,
      receiptPrinting: receiptPrinting,
      onCharge: () => onCheckOut(context, session, plate),
    );
  }
}

class LoadMoreTile extends StatelessWidget {
  const LoadMoreTile({super.key, required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(Space.md),
      child: Center(
        child: loading
            ? const CircularProgressIndicator()
            : OutlinedButton(
                onPressed: () => context.read<CheckOutCubit>().loadMore(),
                child: Text(context.l10n.actionLoadMore),
              ),
      ),
    );
  }
}
