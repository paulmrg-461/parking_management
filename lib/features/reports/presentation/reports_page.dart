import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/failure_messages.dart';
import '../../../core/money/money.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/receipt/payment_method.dart';
import '../../../core/receipt/pdf_share.dart';
import '../../../core/utils/formatters.dart';
import '../../lots/application/lots_cubit.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/filter_bar.dart';
import '../../../core/widgets/metric_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/submission_feedback.dart';
import '../../../core/widgets/sync_badge.dart';
import '../../emergency/presentation/emergency_action.dart';
import '../application/reports_cubit.dart';
import '../domain/entities/online_payment_report.dart';
import '../domain/entities/reservation_report.dart';
import 'report_csv.dart';
import 'report_pdf.dart';
import 'widgets/category_bar_list.dart';
import 'widgets/hourly_traffic_chart.dart';
import 'widgets/lot_comparison.dart';
import 'widgets/forecast_accuracy_section.dart';
import 'widgets/period_comparison_section.dart';
import 'widgets/revenue_by_day_chart.dart';

/// Admin reports screen: a date-range picker driving a revenue report
/// (total, by-day chart, by-category breakdown) and a current occupancy
/// snapshot (total open, by-category breakdown).
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

enum _RangePreset { today, last7, last30, thisMonth, lastMonth }

class _ReportsPageState extends State<ReportsPage> {
  int _comparisonMonths = 6;
  late DateTimeRange _range;
  _RangePreset? _preset = _RangePreset.last30;
  bool _allLots = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _range = DateTimeRange(
      start: today.subtract(const Duration(days: 29)),
      end: today,
    );
    _load();
  }

  void _selectPreset(_RangePreset preset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final range = switch (preset) {
      _RangePreset.today => DateTimeRange(start: today, end: today),
      _RangePreset.last7 => DateTimeRange(
        start: today.subtract(const Duration(days: 6)),
        end: today,
      ),
      _RangePreset.last30 => DateTimeRange(
        start: today.subtract(const Duration(days: 29)),
        end: today,
      ),
      _RangePreset.thisMonth => DateTimeRange(
        start: DateTime(today.year, today.month, 1),
        end: today,
      ),
      _RangePreset.lastMonth => DateTimeRange(
        start: DateTime(today.year, today.month - 1, 1),
        end: DateTime(today.year, today.month, 0),
      ),
    };
    setState(() {
      _preset = preset;
      _range = range;
    });
    _load();
  }

  void _load() {
    unawaited(
      context.read<ReportsCubit>().loadReports(
        startDate: _range.start,
        endDate: _range.end,
        allLots: _allLots,
        comparisonMonths: _comparisonMonths,
      ),
    );
  }

  String? _lotName(BuildContext context, bool allLots) {
    if (allLots) {
      return context.l10n.reportsAllLots;
    }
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

  Future<void> _export(BuildContext context) async {
    final state = context.read<ReportsCubit>().state;
    if (state is! ReportsLoaded || _exporting) {
      return;
    }
    setState(() => _exporting = true);
    try {
      final bytes = await buildRevenueReportPdf(
        l10n: context.l10n,
        revenue: state.revenue,
        headline: context.l10n.reportsTitle,
        lotName: _lotName(context, state.allLots),
        previousTotal: state.previousTotal,
        deltaPercent: state.deltaPercent,
        hourly: state.hourly,
        comparison: state.comparison,
      );
      if (!context.mounted) {
        return;
      }
      await sharePdfBytes(
        context,
        bytes: bytes,
        filename: pdfFileName('reporte', _range.start, _range.end),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  Future<void> _copyCsv(BuildContext context) async {
    final state = context.read<ReportsCubit>().state;
    if (state is! ReportsLoaded) {
      return;
    }
    await Clipboard.setData(
      ClipboardData(
        text: reportCsv(
          revenue: state.revenue,
          previousTotal: state.previousTotal,
          deltaPercent: state.deltaPercent,
          hourly: state.hourly,
          comparison: state.comparison,
        ),
      ),
    );
    if (context.mounted) {
      showInfoSnack(context, context.l10n.reportsCsvCopied);
    }
  }

  Future<void> _pickRange(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: _range,
    );
    if (picked != null) {
      setState(() {
        _range = picked;
        _preset = null;
      });
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.reportsTitle),
        actions: [
          AppIconButton(
            key: const Key('reports_assistant'),
            icon: Icons.auto_awesome_outlined,
            tooltip: l10n.assistantOpenTooltip,
            onPressed: () => context.push('/report-assistant'),
          ),
          AppIconButton(
            icon: Icons.ios_share,
            tooltip: l10n.actionExportPdf,
            onPressed: () => _export(context),
          ),
          AppIconButton(
            icon: Icons.table_view_outlined,
            tooltip: l10n.reportsExportCsv,
            onPressed: () => _copyCsv(context),
          ),
          const EmergencyAction(),
          const SyncBadge(),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.md),
            child: FilterBar(
              summary:
                  '${Formatters.date(_range.start)} — '
                  '${Formatters.date(_range.end)}',
              children: [
                for (final (preset, label) in [
                  (_RangePreset.today, l10n.reportsToday),
                  (_RangePreset.last7, l10n.reportsLast7),
                  (_RangePreset.last30, l10n.reportsLast30),
                  (_RangePreset.thisMonth, l10n.reportsThisMonth),
                  (_RangePreset.lastMonth, l10n.reportsLastMonth),
                ])
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: Layout.minTouch,
                    ),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _preset == preset,
                      showCheckmark: false,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => _selectPreset(preset),
                    ),
                  ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Layout.minTouch),
                  child: OutlinedButton.icon(
                    onPressed: () => _pickRange(context),
                    icon: const Icon(Icons.date_range),
                    label: Text(l10n.reportsRangeTooltip),
                  ),
                ),
                Tooltip(
                  message: l10n.reportsAllLotsHint,
                  child: FilterChip(
                    selected: _allLots,
                    showCheckmark: false,
                    avatar: const Icon(Icons.location_city_outlined, size: 18),
                    label: Text(l10n.reportsAllLots),
                    onSelected: (value) {
                      setState(() => _allLots = value);
                      _load();
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => _load(),
              child: BlocBuilder<ReportsCubit, ReportsState>(
                builder: (context, state) => AsyncView<ReportsLoaded>(
                  status: _status(context, state),
                  builder: (loaded) => _ReportsBody(
                    range: _range,
                    loaded: loaded,
                    onMonthsChanged: (months) {
                      setState(() => _comparisonMonths = months);
                      unawaited(
                        context.read<ReportsCubit>().loadComparison(
                          months: months,
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  AsyncStatus<ReportsLoaded> _status(
    BuildContext context,
    ReportsState state,
  ) => switch (state) {
    ReportsInitial() || ReportsLoading() => const AsyncLoading(),
    ReportsFailure(:final message, :final failure) => AsyncFailed(
      context.l10n.errorText(message, failure),
      _load,
    ),
    final ReportsLoaded loaded => AsyncReady(loaded),
  };
}

class _ReportsBody extends StatelessWidget {
  const _ReportsBody({
    required this.range,
    required this.loaded,
    required this.onMonthsChanged,
  });

  final DateTimeRange range;
  final ReportsLoaded loaded;
  final ValueChanged<int> onMonthsChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final textTheme = Theme.of(context).textTheme;
    final revenue = loaded.revenue;
    final occupancy = loaded.occupancy;
    final occupancyLabel = occupancy.totalCapacity > 0
        ? l10n.reportsOccupancyOf(occupancy.totalOpen, occupancy.totalCapacity)
        : l10n.reportsOpenSessions(occupancy.totalOpen);
    return ListView(
      padding: const EdgeInsets.all(Space.md),
      children: [
        MetricCard(
          icon: Icons.payments_outlined,
          tone: MetricTone.primary,
          label: l10n.reportsTotalRevenue,
          value: Formatters.money(revenue.total),
          caption: l10n.monthlyPassPeriod(
            Formatters.date(range.start),
            Formatters.date(range.end),
          ),
          trailing: loaded.deltaPercent == null
              ? null
              : _DeltaRow(
                  delta: loaded.deltaPercent!,
                  previous: loaded.previousTotal!,
                ),
        ),
        if (revenue.passRevenue > 0 || revenue.totalDiscounts > 0) ...[
          const SizedBox(height: Space.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (revenue.passRevenue > 0)
                  Expanded(
                    child: MetricCard(
                      icon: Icons.card_membership,
                      label: l10n.reportsPassRevenue,
                      value: Formatters.money(revenue.passRevenue),
                    ),
                  ),
                if (revenue.passRevenue > 0 && revenue.totalDiscounts > 0)
                  const SizedBox(width: Space.sm),
                if (revenue.totalDiscounts > 0)
                  Expanded(
                    child: MetricCard(
                      icon: Icons.percent,
                      label: l10n.reportsTotalDiscounts,
                      value: Formatters.money(revenue.totalDiscounts),
                      caption: l10n.reportsDiscountedSessions(
                        revenue.discountedSessions,
                      ),
                      tone: MetricTone.warning,
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (loaded.allLots && revenue.byLot.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          SectionHeader(
            icon: Icons.location_city_outlined,
            title: l10n.reportsByLot,
          ),
          const SizedBox(height: Space.sm),
          LotComparison(lots: revenue.byLot),
        ],
        if (revenue.discountAudit.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          SectionHeader(
            icon: Icons.percent,
            title: l10n.reportsDiscountLog,
            action: Text(
              '${revenue.discountAudit.length}',
              style: textTheme.labelMedium,
            ),
          ),
          for (final discount in revenue.discountAudit)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.percent, size: 20),
              title: Text(
                '${discount.plate} · ${Formatters.dateTime(discount.discountAt)}',
              ),
              subtitle: Text(
                [
                  if (discount.reason != null) discount.reason!,
                  l10n.reportsDiscountBy(discount.admin),
                  if (discount.ticketNumber != null) discount.ticketNumber!,
                ].join(' · '),
              ),
              trailing: Text(
                '-${Formatters.money(discount.discountAmount)}',
                style: textTheme.titleSmall,
              ),
            ),
        ],
        if (revenue.passByPayment.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          SectionHeader(
            icon: Icons.card_membership,
            title: l10n.reportsPassRevenue,
          ),
          const SizedBox(height: Space.sm),
          CategoryBarList(
            items: [
              for (final payment in revenue.passByPayment)
                CategoryBarItem(
                  label: paymentMethodLabel(l10n, payment.paymentMethod),
                  value: payment.amount,
                ),
            ],
            formatValue: Formatters.money,
          ),
        ],
        const SizedBox(height: Space.lg),
        SectionHeader(icon: Icons.show_chart, title: l10n.reportsRevenueByDay),
        const SizedBox(height: Space.sm),
        RevenueByDayChart(byDay: revenue.byDay),
        const SizedBox(height: Space.lg),
        SectionHeader(
          icon: Icons.schedule_outlined,
          title: l10n.reportsHourlyTitle,
          subtitle: l10n.reportsHourlySubtitle,
        ),
        const SizedBox(height: Space.sm),
        HourlyTrafficChart(traffic: loaded.hourly),
        const SizedBox(height: Space.lg),
        const SizedBox(height: Space.lg),
        PeriodComparisonSection(
          comparison: loaded.comparison,
          months: loaded.comparisonMonths,
          loading: loaded.comparisonLoading,
          failed: loaded.comparisonFailed,
          activeLotOnly: loaded.allLots,
          onMonthsChanged: onMonthsChanged,
          onRetry: () => context.read<ReportsCubit>().loadComparison(
            months: loaded.comparisonMonths,
          ),
        ),
        SectionHeader(
          icon: Icons.event_available_outlined,
          title: l10n.reportsReservationsTitle,
          subtitle: l10n.reportsReservationsSubtitle,
        ),
        const SizedBox(height: Space.sm),
        _ReservationMetrics(report: loaded.reservations),
        if (loaded.reservations.waitlist.hasData) ...[
          const SizedBox(height: Space.md),
          SectionHeader(
            icon: Icons.hourglass_top_outlined,
            title: l10n.reportWaitlistTitle,
          ),
          const SizedBox(height: Space.sm),
          _WaitlistMetrics(report: loaded.reservations.waitlist),
        ],
        if (loaded.onlinePayments.hasData) ...[
          const SizedBox(height: Space.lg),
          SectionHeader(
            icon: Icons.qr_code_2_outlined,
            title: l10n.reportOnlinePayments,
          ),
          const SizedBox(height: Space.sm),
          _OnlinePaymentsCard(report: loaded.onlinePayments),
        ],
        const SizedBox(height: Space.lg),
        const SizedBox(height: Space.lg),
        const ForecastAccuracySection(),
        SectionHeader(
          icon: Icons.category_outlined,
          title: l10n.reportsRevenueByCategory,
        ),
        const SizedBox(height: Space.sm),
        CategoryBarList(
          items: [
            for (final category in revenue.byCategory)
              CategoryBarItem(
                label: category.categoryName,
                value: category.amount,
              ),
          ],
          formatValue: Formatters.money,
        ),
        if (revenue.byPayment.isNotEmpty) ...[
          const SizedBox(height: Space.lg),
          SectionHeader(
            icon: Icons.credit_card_outlined,
            title: l10n.reportsRevenueByPayment,
          ),
          const SizedBox(height: Space.sm),
          CategoryBarList(
            items: [
              for (final payment in revenue.byPayment)
                CategoryBarItem(
                  label: paymentMethodLabel(l10n, payment.paymentMethod),
                  value: payment.amount,
                ),
            ],
            formatValue: Formatters.money,
          ),
        ],
        if (loaded.whatsapp.hasData) ...[
          const SizedBox(height: Space.lg),
          SectionHeader(icon: Icons.chat_outlined, title: l10n.reportsWhatsapp),
          const SizedBox(height: Space.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: MetricCard(
                    icon: Icons.send_outlined,
                    label: l10n.reportsWhatsappSent,
                    value: '${loaded.whatsapp.sent}',
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: MetricCard(
                    icon: Icons.error_outline,
                    label: l10n.reportsWhatsappFailed,
                    value: '${loaded.whatsapp.failed}',
                    tone: loaded.whatsapp.failed > 0
                        ? MetricTone.danger
                        : MetricTone.neutral,
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: MetricCard(
                    icon: Icons.schedule,
                    label: l10n.reportsWhatsappPending,
                    value: '${loaded.whatsapp.pending}',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          for (final day in loaded.whatsapp.byDay)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Expanded(child: Text(Formatters.date(day.date))),
                  Text(
                    l10n.reportsWhatsappDay(day.sent, day.failed),
                    style: textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: Space.lg),
        SectionHeader(
          icon: Icons.local_parking_outlined,
          title: l10n.reportsOccupancy,
        ),
        const SizedBox(height: Space.sm),
        MetricCard(
          icon: Icons.directions_car_outlined,
          label: l10n.reportsOccupancy,
          value: occupancyLabel,
          caption: occupancy.totalCapacity > 0
              ? '${(occupancy.totalOpen * 100 / occupancy.totalCapacity).round()}%'
              : null,
        ),
        const SizedBox(height: Space.sm),
        CategoryBarList(
          items: [
            for (final category in occupancy.byCategory)
              CategoryBarItem(
                label: category.capacity > 0
                    ? '${category.categoryName} '
                          '(${category.count}/${category.capacity})'
                    : category.categoryName,
                value: category.count,
              ),
          ],
          formatValue: (value) => value.toString(),
        ),
      ],
    );
  }
}

class _DeltaRow extends StatelessWidget {
  const _DeltaRow({required this.delta, required this.previous});

  final int delta;
  final int previous;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final color = delta > 0
        ? scheme.primary
        : delta < 0
        ? scheme.error
        : scheme.onSurfaceVariant;
    final sign = delta > 0 ? '+' : '';
    return Semantics(
      label: l10n.reportsVsPrevious('$sign$delta'),
      child: Wrap(
        spacing: Space.xs,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(
            delta >= 0 ? Icons.trending_up : Icons.trending_down,
            size: 18,
            color: color,
          ),
          Text(
            l10n.reportsVsPrevious('$sign$delta'),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: color),
          ),
          Text(
            l10n.reportsPreviousTotal(Formatters.money(previous)),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// The queue behind those holds: joined, offered and claimed turns.
class _WaitlistMetrics extends StatelessWidget {
  const _WaitlistMetrics({required this.report});

  final WaitlistReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final conversion = report.conversion;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: MetricCard(
            icon: Icons.hourglass_top_outlined,
            label: l10n.reportWaitlistJoined,
            value: '${report.joined}',
            caption: l10n.waitlistWaitingCount(report.waiting),
          ),
        ),
        const SizedBox(width: Space.sm),
        Expanded(
          child: MetricCard(
            icon: Icons.assignment_turned_in_outlined,
            label: l10n.reportWaitlistClaimed,
            value: '${report.claimed}',
            caption: conversion == null
                ? l10n.reportWaitlistOffered
                : '${l10n.reportWaitlistOffered}: ${report.offered} · '
                      '$conversion%',
          ),
        ),
      ],
    );
  }
}

/// Holds created in the window: how many, how many came from the web and how
/// they ended. A quiet lot shows zeros instead of hiding the section, so the
/// owner can tell "no bookings" from "feature off".
class _ReservationMetrics extends StatelessWidget {
  const _ReservationMetrics({required this.report});

  final ReservationReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final conversion = report.publicConversion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: MetricCard(
                  icon: Icons.public,
                  label: l10n.reportsReservationsPublic,
                  value: '${report.public}',
                  caption: conversion == null
                      ? null
                      : l10n.reportsReservationsConversion(conversion),
                  tone: MetricTone.primary,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: MetricCard(
                  icon: Icons.event_busy_outlined,
                  label: l10n.reportsReservationsClosed,
                  value: '${report.cancelled + report.expired}',
                  caption: l10n.reportsReservationsClosedHint(
                    report.cancelled,
                    report.expired,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(
          l10n.reportsReservationsTotal(report.total, report.app, report.used),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}


/// Online money of the window: total approved plus one row per intent, so the
/// bank statement can be matched by reference.
class _OnlinePaymentsCard extends StatelessWidget {
  const _OnlinePaymentsCard({required this.report});

  final OnlinePaymentReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.reportsTotalRevenue,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(
                  Money.format(report.total),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const Divider(height: Space.lg),
            for (final item in report.items) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.plate.isEmpty
                                ? item.reference
                                : '${item.plate} · ${item.reference}',
                            style: theme.textTheme.bodyMedium,
                          ),
                          Text(
                            [
                              l10n.reportOnlineReference,
                              if (item.method != null && item.method!.isNotEmpty)
                                item.method!,
                              if (item.approvedAt != null)
                                Formatters.dateTime(item.approvedAt!),
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    Text(
                      Money.format(item.amount),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
