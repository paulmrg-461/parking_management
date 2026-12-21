import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/utils/whatsapp_launcher.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../settings/domain/whatsapp_url.dart';
import '../../../../core/widgets/section_header.dart';
import '../../../evidence/application/session_evidence_loader.dart';
import '../../../feedback/application/feedback_link_resolver.dart';
import '../../../receipt_printing/application/receipt_printing.dart';
import '../../application/vehicle_history_cubit.dart';
import '../../domain/entities/vehicle_history.dart';
import '../customer_message.dart';
import 'history_actions.dart';
import 'history_header_card.dart';
import 'history_dialogs.dart';
import 'history_session_tile.dart';
import 'history_timeline_entry.dart';

class HistoryBody extends StatefulWidget {
  const HistoryBody({
    super.key,
    required this.history,
    required this.canBlacklist,
    required this.onCharge,
    required this.onCheckIn,
    this.evidenceLoader,
    this.feedbackLinks,
    this.receiptPrinting,
  });

  final VehicleHistory history;
  final bool canBlacklist;
  final void Function(BuildContext context, String plate) onCharge;
  final void Function(BuildContext context, String plate) onCheckIn;
  final SessionEvidenceLoader? evidenceLoader;
  final FeedbackLinkResolver? feedbackLinks;
  final ReceiptPrinting? receiptPrinting;

  @override
  State<HistoryBody> createState() => HistoryBodyState();
}

class HistoryBodyState extends State<HistoryBody> {
  int? _lotFilter;

  VehicleHistory get history => widget.history;
  bool get canBlacklist => widget.canBlacklist;

  List<VehicleHistorySession> get _sessions => _lotFilter == null
      ? history.sessions
      : [
          for (final session in history.sessions)
            if (session.lotId == _lotFilter) session,
        ];

  Future<void> _editNotes(BuildContext context) async {
    final notes = await showDialog<String>(
      context: context,
      builder: (_) => HistoryNotesDialog(initial: history.notes ?? ''),
    );
    if (notes != null && context.mounted) {
      await context.read<VehicleHistoryCubit>().updateFlags(notes: notes);
    }
  }

  Future<void> _editOwner(BuildContext context) async {
    final result = await showDialog<({String name, String phone})>(
      context: context,
      builder: (_) => HistoryOwnerDialog(
        initialName: history.ownerName ?? '',
        initialPhone: history.ownerPhone ?? '',
      ),
    );
    if (result != null && context.mounted) {
      await context.read<VehicleHistoryCubit>().updateFlags(
        ownerName: result.name,
        ownerPhone: result.phone,
      );
    }
  }

  Future<void> _writeOnWhatsapp(BuildContext context) async {
    final phone = history.ownerPhone;
    if (phone == null) {
      return;
    }
    final url = whatsappUrl(
      phone,
      text: generalWhatsappMessage(l10n: context.l10n, plate: history.plate),
    );
    await openWhatsapp(context, url);
  }

  Future<void> _toggleBlacklist(BuildContext context) async {
    final l10n = context.l10n;
    final blocking = !history.isBlacklisted;
    final confirmed = await ConfirmDialog.show(
      context,
      ConfirmDialog(
        title: blocking ? l10n.vehicleBlacklistTitle : l10n.vehicleUnblockTitle,
        body: blocking
            ? l10n.vehicleBlacklistBody(history.plate)
            : l10n.vehicleUnblockBody(history.plate),
        confirmLabel: blocking ? l10n.vehicleBlacklist : l10n.vehicleUnblock,
        destructive: blocking,
      ),
    );
    if (confirmed && context.mounted) {
      await context.read<VehicleHistoryCubit>().updateFlags(
        blacklisted: blocking,
      );
    }
  }

  Future<void> _refresh() =>
      context.read<VehicleHistoryCubit>().search(history.plate);

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.lg),
        children: [
          HistoryHeaderCard(history: history),
          if (history.notes != null && history.notes!.isNotEmpty)
            HistoryNotesCard(notes: history.notes!),
          const SizedBox(height: Space.xs),
          HistoryActions(
            history: history,
            canBlacklist: canBlacklist,
            onOwner: () => _editOwner(context),
            onNotes: () => _editNotes(context),
            onWhatsapp: () => _writeOnWhatsapp(context),
            onCheckIn: () => widget.onCheckIn(context, history.plate),
            onBlacklist: () => _toggleBlacklist(context),
          ),
          if (history.lots.length > 1 && history.currentLotVisits > 0) ...[
            const SizedBox(height: Space.sm),
            Text(
              context.l10n.vehicleHistoryCurrentLotVisits(
                history.currentLotVisits,
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: Space.lg),
          _sessionsHeader(context),
          const SizedBox(height: Space.sm),
          ..._sessionRows(context),
        ],
      ),
    );
  }

  Widget _sessionsHeader(BuildContext context) {
    final l10n = context.l10n;
    return SectionHeader(
      icon: Icons.timeline,
      title: l10n.vehicleHistorySessions,
      action: history.lots.length <= 1
          ? null
          : DropdownButton<int?>(
              value: _lotFilter,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(l10n.vehicleHistoryAllLots),
                ),
                for (final lot in history.lots)
                  DropdownMenuItem(value: lot.id, child: Text(lot.name)),
              ],
              onChanged: (value) => setState(() => _lotFilter = value),
            ),
    );
  }

  List<Widget> _sessionRows(BuildContext context) {
    final sessions = _sessions;
    if (sessions.isEmpty) {
      return [_noSessions(context)];
    }
    return [
      for (var index = 0; index < sessions.length; index++)
        HistoryTimelineEntry(
          open: sessions[index].status == 'open',
          last: index == sessions.length - 1,
          child: HistorySessionTile(
            session: sessions[index],
            plate: history.plate,
            phone: history.ownerPhone,
            onCharge: widget.onCharge,
            evidenceLoader: widget.evidenceLoader,
            feedbackLinks: widget.feedbackLinks,
            receiptPrinting: widget.receiptPrinting,
          ),
        ),
    ];
  }

  /// Nothing to list: either the vehicle has no visits yet (offer to register
  /// one) or the lot filter hides them all (offer to clear it).
  Widget _noSessions(BuildContext context) {
    final l10n = context.l10n;
    final filtered = history.sessions.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        children: [
          Icon(
            Icons.history_toggle_off,
            size: Space.xxl,
            color: Theme.of(context).colorScheme.outline,
          ),
          const SizedBox(height: Space.sm),
          Text(l10n.vehicleHistoryNoSessions, textAlign: TextAlign.center),
          const SizedBox(height: Space.sm),
          if (filtered)
            OutlinedButton.icon(
              onPressed: () => setState(() => _lotFilter = null),
              icon: const Icon(Icons.filter_alt_off_outlined),
              label: Text(l10n.vehicleHistoryAllLots),
            )
          else if (history.openSessions == 0)
            FilledButton.tonalIcon(
              onPressed: () => widget.onCheckIn(context, history.plate),
              icon: const Icon(Icons.login),
              label: Text(l10n.vehicleCheckInAction),
            ),
        ],
      ),
    );
  }
}
