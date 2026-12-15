import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/elapsed.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/app_icon_button.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/error_state.dart';
import '../../../../core/widgets/plate_text.dart';
import '../../../../core/widgets/receipt_card.dart';
import '../../../../core/widgets/skeleton.dart';
import '../../../../core/widgets/status_chip.dart';
import '../../../evidence/application/evidence_link_resolver.dart';
import '../../../evidence/presentation/receipt_evidence_url.dart';
import '../../../receipt_printing/application/receipt_printing.dart';
import '../../../receipt_printing/presentation/receipt_print_sheet.dart';
import '../../application/check_in_cubit.dart';
import '../../domain/entities/parking_session.dart';
import 'check_in_helpers.dart';

/// Collapsible "vehicles inside" header: shows the count and hides the list
/// when the operator is focused on the form.
class SessionsHeader extends StatelessWidget {
  const SessionsHeader({super.key, required this.open, required this.onToggle});

  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: Space.xl),
        Semantics(
          button: true,
          expanded: open,
          child: Material(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(Radii.sm),
            child: InkWell(
              key: const Key('sessions_toggle'),
              borderRadius: BorderRadius.circular(Radii.sm),
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Layout.minTouch),
                child: _headerRow(context),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.sm),
      ],
    );
  }

  Widget _headerRow(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: Row(
        children: [
          Icon(Icons.local_parking_outlined, size: 20, color: scheme.primary),
          const SizedBox(width: Space.sm),
          Expanded(child: _title(context)),
          AnimatedRotation(
            turns: open ? 0 : -0.25,
            duration: Motion.short,
            child: const Icon(Icons.expand_more, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _title(BuildContext context) =>
      BlocBuilder<CheckInCubit, CheckInState>(
        buildWhen: (previous, current) =>
            previous.sessions.length != current.sessions.length,
        builder: (context, state) => Row(
          children: [
            Flexible(
              child: Text(
                context.l10n.openSessionsTitle,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (state.sessions.isNotEmpty) ...[
              const SizedBox(width: Space.sm),
              Badge(label: Text('${state.sessions.length}')),
            ],
          ],
        ),
      );
}

/// Lazily built list of open sessions; rebuilds only when the list (or its
/// load status) changes, never on form submissions. Covers the four states:
/// skeleton, list, empty (with a CTA back to the form) and error (retry).
class OpenSessionsSliver extends StatelessWidget {
  const OpenSessionsSliver({
    super.key,
    this.onMarkExit,
    this.onRegister,
    this.evidenceLinks,
    this.receiptPrinting,
  });

  final MarkExitCallback? onMarkExit;

  /// Empty-state call to action: put the cursor back on the plate field.
  final VoidCallback? onRegister;

  final EvidenceLinkResolver? evidenceLinks;
  final ReceiptPrinting? receiptPrinting;

  static const _stateHeight = 260.0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CheckInCubit, CheckInState>(
      buildWhen: (previous, current) =>
          previous.status != current.status ||
          previous.sessions != current.sessions,
      builder: (context, state) {
        if (state.status == SessionsStatus.loading && state.sessions.isEmpty) {
          return const SliverToBoxAdapter(
            child: SizedBox(height: 180, child: SkeletonList(itemCount: 3)),
          );
        }
        if (state.sessions.isEmpty) {
          return SliverToBoxAdapter(child: _emptyOrError(context, state));
        }
        return SliverList.builder(
          itemCount: state.sessions.length,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.xs,
            ),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: SessionTile(
                session: state.sessions[index],
                onMarkExit: onMarkExit,
                evidenceLinks: evidenceLinks,
                receiptPrinting: receiptPrinting,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _emptyOrError(BuildContext context, CheckInState state) {
    final l10n = context.l10n;
    final error = state.loadError;
    return SizedBox(
      height: _stateHeight,
      child: error == null
          ? EmptyState(
              icon: Icons.local_parking_outlined,
              message: l10n.openSessionsEmpty,
              action: onRegister == null
                  ? null
                  : FilledButton.tonalIcon(
                      key: const Key('check_in_empty_register'),
                      onPressed: onRegister,
                      icon: const Icon(Icons.login),
                      label: Text(l10n.checkOutGoToCheckIn),
                    ),
            )
          : ErrorState(
              message: l10n.errorText(error, state.loadFailure),
              onRetry: () => context.read<CheckInCubit>().loadOpenSessions(),
            ),
    );
  }
}

/// One vehicle inside: plate, entry, elapsed time and the two row actions.
class SessionTile extends StatelessWidget {
  const SessionTile({
    super.key,
    required this.session,
    this.onMarkExit,
    this.evidenceLinks,
    this.receiptPrinting,
  });

  final ParkingSession session;
  final MarkExitCallback? onMarkExit;
  final EvidenceLinkResolver? evidenceLinks;
  final ReceiptPrinting? receiptPrinting;

  bool get _pending => session.status == ParkingSessionStatus.pendingSync;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      title: Align(
        alignment: AlignmentDirectional.centerStart,
        child: PlateText(session.plate),
      ),
      subtitle: Text(
        '${l10n.sessionEntry(Formatters.dateTime(session.entryTime))}'
        ' · ${elapsedLabel(l10n, session.entryTime)}'
        ' · ${l10n.sessionPhotos(session.photoCount)}'
        '${session.leftKeys ? ' · ${l10n.checkInLeftKeysShort}' : ''}',
      ),
      trailing: _pending
          ? StatusChip(
              label: l10n.statusPendingSync,
              tone: StatusTone.pending,
              icon: Icons.sync,
            )
          : _actions(context),
      onTap: () => _viewReceipt(context),
    );
  }

  Widget _actions(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AppIconButton(
        icon: Icons.receipt_long_outlined,
        tooltip: context.l10n.receiptView,
        onPressed: () => _viewReceipt(context),
      ),
      AppIconButton(
        icon: Icons.logout,
        tooltip: context.l10n.markExit,
        onPressed: () => (onMarkExit ?? markExit)(context, session.plate),
      ),
    ],
  );

  Future<void> _viewReceipt(BuildContext context) async {
    final evidenceUrl = _pending
        ? null
        : await receiptEvidenceUrl(session.id, resolver: evidenceLinks);
    if (!context.mounted) {
      return;
    }
    final data = ReceiptData(
      kind: ReceiptKind.checkIn,
      plate: session.plate,
      entryTime: session.entryTime,
      photoCount: session.photoCount,
      pendingSync: _pending,
      evidenceUrl: evidenceUrl,
    );
    await showReceipt(
      context,
      data,
      onPrint: () => showReceiptPrintSheet(
        context,
        data,
        printing: receiptPrinting,
      ),
    );
  }
}
