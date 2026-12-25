import 'package:flutter/material.dart';

import '../../../../core/l10n/failure_messages.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/tokens.dart';
import '../../../../core/widgets/notice_banner.dart';
import '../../domain/entities/fiscal_customer.dart';
import '../../domain/entities/fiscal_outcome.dart';
import '../fiscal_notice_controller.dart';

/// Tells the operator that the payment is saved, what happened to its invoice
/// and what to do next. On screen only: it never reaches a printed receipt.
class FiscalNotice extends StatelessWidget {
  const FiscalNotice({super.key, required this.controller});

  final FiscalNoticeController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => controller.visible
        ? _banner(context.l10n, controller.outcome)
        : const SizedBox.shrink(),
  );

  Widget _banner(AppLocalizations l10n, FiscalOutcome outcome) =>
      switch (outcome) {
        FiscalNotApplicable() => const SizedBox.shrink(),
        FiscalNotIssued() => _notIssued(l10n, outcome),
        FiscalIssued(:final document) when !outcome.customerIgnored =>
          NoticeBanner(
            tone: NoticeTone.success,
            title: l10n.invoicingIssued(document.fullNumber),
          ),
        FiscalIssued(:final document, :final request) => NoticeBanner(
          title: l10n.fiscalCustomerIgnoredTitle(document.fullNumber),
          lines: [
            switch (request.source) {
              FiscalSource.session => l10n.fiscalIgnoredSession,
              FiscalSource.passPayment => l10n.fiscalIgnoredPass,
            },
            ..._customerLine(l10n, request.customer),
          ],
        ),
      };

  Widget _notIssued(AppLocalizations l10n, FiscalNotIssued outcome) =>
      NoticeBanner(
        title: controller.retrying
            ? l10n.fiscalRetrying
            : _notIssuedTitle(l10n, outcome.kind),
        lines: [
          if (outcome.kind != FiscalFailureKind.paymentQueued)
            l10n.failure(outcome.failure),
          ..._nextSteps(l10n, outcome),
          ..._customerLine(l10n, outcome.request.customer),
        ],
        action: outcome.canRetry ? _RetryButton(controller: controller) : null,
      );

  static String _notIssuedTitle(
    AppLocalizations l10n,
    FiscalFailureKind kind,
  ) => switch (kind) {
    FiscalFailureKind.paymentQueued => l10n.fiscalQueuedTitle,
    FiscalFailureKind.unconfirmed => l10n.fiscalUnconfirmedTitle,
    FiscalFailureKind.offline ||
    FiscalFailureKind.rejected => l10n.fiscalNotIssuedTitle,
  };

  static List<String> _nextSteps(
    AppLocalizations l10n,
    FiscalNotIssued outcome,
  ) => [
    ...switch (outcome.kept) {
      KeptCustomer.onServer => [l10n.fiscalKeptServer],
      KeptCustomer.onDevice => [l10n.fiscalKeptDevice],
      KeptCustomer.no => const <String>[],
    },
    if (outcome.canRetry) l10n.fiscalRetrySafe,
    if (!outcome.isFinal && outcome.kept == KeptCustomer.no)
      _later(l10n, outcome),
    if (outcome.serverWillIssuePos)
      switch (outcome.kept) {
        KeptCustomer.onDevice => l10n.fiscalServerPosUnlessSent,
        _ when outcome.request.customer == null => l10n.fiscalServerPosOnly,
        _ => l10n.fiscalServerPos,
      },
  ];

  /// Where the operator can issue it later.
  static String _later(AppLocalizations l10n, FiscalNotIssued outcome) =>
      switch ((outcome.request.source, outcome.kind)) {
        (FiscalSource.passPayment, _) => l10n.fiscalLaterPass,
        (_, FiscalFailureKind.paymentQueued) => l10n.fiscalLaterQueued,
        _ => l10n.fiscalLaterSession,
      };

  /// What was typed stays readable, so it can be used later.
  static List<String> _customerLine(
    AppLocalizations l10n,
    FiscalCustomer? customer,
  ) => [
    if (customer != null)
      l10n.fiscalCustomerData(
        [
          '${customer.documentType.wire} ${customer.documentNumber}',
          customer.name,
          ?customer.email,
        ].join(' · '),
      ),
  ];
}

class _RetryButton extends StatelessWidget {
  const _RetryButton({required this.controller});

  final FiscalNoticeController controller;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
    key: const Key('fiscal_retry'),
    onPressed: controller.retrying ? null : controller.retry,
    icon: controller.retrying
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.refresh),
    label: Text(context.l10n.fiscalRetryAction),
  );
}

/// The notice of a payment that shows no receipt.
Future<void> showFiscalNotice(
  BuildContext context,
  FiscalNoticeController controller, {
  String? title,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (context) => AlertDialog(
    key: const Key('fiscal_notice_dialog'),
    scrollable: true,
    title: Text(title ?? context.l10n.fiscalPassNoticeTitle),
    content: SizedBox(
      width: Layout.maxForm,
      child: FiscalNotice(controller: controller),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.l10n.receiptClose),
      ),
    ],
  ),
);
