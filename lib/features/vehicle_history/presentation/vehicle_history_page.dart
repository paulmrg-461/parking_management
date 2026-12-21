import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../auth/application/auth_cubit.dart';
import '../../../core/widgets/skeleton.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../../evidence/application/session_evidence_loader.dart';
import '../../feedback/application/feedback_link_resolver.dart';
import '../../receipt_printing/application/receipt_printing.dart';
import '../application/vehicle_history_cubit.dart';
import 'widgets/history_body.dart';

class VehicleHistoryPage extends StatefulWidget {
  const VehicleHistoryPage({
    super.key,
    this.initialPlate,
    this.onCharge,
    this.onCheckIn,
    this.evidenceLoader,
    this.feedbackLinks,
    this.receiptPrinting,
  });

  /// Opens check-out filtered by the plate. Injectable so a widget test can
  /// record it without a router.
  final void Function(BuildContext context, String plate)? onCharge;

  /// Opens check-in for a vehicle that is not inside. Injectable for tests.
  final void Function(BuildContext context, String plate)? onCheckIn;

  /// Injectable for widget tests; production resolves it from the locator.
  final SessionEvidenceLoader? evidenceLoader;
  final FeedbackLinkResolver? feedbackLinks;
  final ReceiptPrinting? receiptPrinting;

  final String? initialPlate;

  @override
  State<VehicleHistoryPage> createState() => _VehicleHistoryPageState();
}

class _VehicleHistoryPageState extends State<VehicleHistoryPage> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    final plate = widget.initialPlate?.trim();
    if (plate != null && plate.isNotEmpty) {
      _controller.text = plate;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(context.read<VehicleHistoryCubit>().search(plate));
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() {
    final plate = _controller.text.trim();
    if (plate.isNotEmpty) {
      unawaited(context.read<VehicleHistoryCubit>().search(plate));
    }
  }

  /// Vehicles are global: blocking one blocks it in every lot, so only a
  /// platform admin may (the server enforces it too, 0158).
  bool _canBlacklist(BuildContext context) {
    try {
      return switch (context.read<AuthCubit>().state) {
        AuthAuthenticated(:final session) => session.user.isPlatformAdmin,
        _ => false,
      };
    } on ProviderNotFoundException {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.vehicleHistoryTitle),
        actions: const [EmergencyAction()],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.md),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: l10n.plateLabel,
                hintText: l10n.plateHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: l10n.historySearchAction,
                  icon: const Icon(Icons.arrow_forward),
                  onPressed: _search,
                ),
              ),
            ),
          ),
          Expanded(
            child: BlocListener<VehicleHistoryCubit, VehicleHistoryState>(
              listenWhen: (previous, current) =>
                  previous.failure != current.failure &&
                  current.failure != null,
              listener: (context, state) {
                final failure = state.failure!;
                showErrorSnack(context, context.l10n.failure(failure));
                context.read<VehicleHistoryCubit>().clearFailure();
              },
              child: BlocBuilder<VehicleHistoryCubit, VehicleHistoryState>(
                builder: (context, state) => switch (state.status) {
                  VehicleHistoryStatus.initial => EmptyState(
                    icon: Icons.history,
                    message: l10n.vehicleHistoryPrompt,
                  ),
                  VehicleHistoryStatus.loading => const SkeletonList(),
                  VehicleHistoryStatus.failure => ErrorState(
                    message: state.failure == null
                        ? l10n.errorUnknown
                        : l10n.failure(state.failure!),
                    onRetry: _search,
                  ),
                  VehicleHistoryStatus.loaded => HistoryBody(
                    key: ValueKey(state.history!.plate),
                    history: state.history!,
                    canBlacklist: _canBlacklist(context),
                    onCharge: widget.onCharge ?? _chargeInCheckOut,
                    onCheckIn: widget.onCheckIn ?? _checkInWithPlate,
                    evidenceLoader: widget.evidenceLoader,
                    feedbackLinks: widget.feedbackLinks,
                    receiptPrinting: widget.receiptPrinting,
                  ),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _chargeInCheckOut(BuildContext context, String plate) =>
    context.push('/check-out?plate=${Uri.encodeQueryComponent(plate)}');

void _checkInWithPlate(BuildContext context, String plate) =>
    context.push('/check-in?plate=${Uri.encodeQueryComponent(plate)}');
