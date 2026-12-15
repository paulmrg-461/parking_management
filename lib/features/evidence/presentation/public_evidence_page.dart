import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/error/failure.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/plate_gate.dart';
import '../../../core/widgets/skeleton.dart';
import '../application/evidence_cubit.dart';
import 'widgets/evidence_body.dart';

/// Public, plate-keyed evidence page opened by the QR/link on the receipt.
/// No login: the link carries the session and the plate is the access key.
class PublicEvidencePage extends StatefulWidget {
  const PublicEvidencePage({
    super.key,
    this.sessionId,
    this.plate,
    this.token,
    this.payReference,
  });

  final int? sessionId;
  final String? plate;

  /// `t` query parameter of the receipt QR; replaces session + plate.
  final String? token;

  /// `pay` query parameter: the customer is back from the gateway and the
  /// page polls this reference until it is decided.
  final String? payReference;

  @override
  State<PublicEvidencePage> createState() => _PublicEvidencePageState();
}

class _PublicEvidencePageState extends State<PublicEvidencePage> {
  final _plate = TextEditingController();
  String? _key;
  bool _plateMissing = false;

  @override
  void initState() {
    super.initState();
    _key = _hasToken ? widget.token : widget.plate;
    if ((_key ?? '').trim().isNotEmpty) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    _plate.dispose();
    super.dispose();
  }

  bool get _hasToken => (widget.token ?? '').trim().isNotEmpty;

  Future<void> _load() {
    final cubit = context.read<EvidenceCubit>();
    return _hasToken
        ? cubit.loadByToken(widget.token)
        : cubit.load(sessionId: widget.sessionId, plate: _key);
  }

  void _unlock() {
    final plate = _plate.text.trim().toUpperCase();
    if (plate.isEmpty) {
      setState(() => _plateMissing = true);
      return;
    }
    setState(() {
      _plateMissing = false;
      _key = plate;
    });
    unawaited(_load());
  }

  Future<void> _open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// A dead link cannot be retried; a connection problem can, and says so.
  Widget _failure(AppLocalizations l10n, Failure? failure) {
    if (failure is NetworkFailure) {
      return ErrorState(
        message: l10n.evidenceLoadFailed,
        onRetry: () => unawaited(_load()),
      );
    }
    return EmptyState(
      icon: Icons.link_off,
      title: l10n.evidenceTitle,
      message: l10n.evidenceInvalid,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.evidenceTitle)),
      body: BlocBuilder<EvidenceCubit, EvidenceState>(
        builder: (context, state) {
          if ((_key ?? '').trim().isEmpty) {
            final invalid =
                widget.sessionId == null || widget.sessionId! <= 0;
            return PlateGate(
              title: l10n.evidenceGateTitle,
              helper: l10n.evidenceGateHint,
              submitLabel: l10n.evidenceUnlock,
              fieldKey: const Key('evidence_plate'),
              submitKey: const Key('evidence_unlock'),
              controller: _plate,
              onSubmit: (_) => _unlock(),
              errorMessage: _plateMissing ? l10n.evidencePlateRequired : null,
              blockedMessage: invalid ? l10n.evidenceInvalid : null,
            );
          }
          return switch (state.status) {
            EvidenceStatus.initial ||
            EvidenceStatus.loading => const SkeletonCardList(itemCount: 3),
            EvidenceStatus.failure => _failure(l10n, state.failure),
            EvidenceStatus.loaded => EvidenceBody(
              evidence: state.evidence!,
              onOpen: _open,
              payReference: widget.payReference,
            ),
          };
        },
      ),
    );
  }
}
