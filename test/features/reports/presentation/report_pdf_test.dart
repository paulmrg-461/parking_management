import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/l10n/l10n.dart';
import 'package:parking_management/features/reports/domain/entities/hourly_traffic.dart';
import 'package:parking_management/features/reports/domain/entities/revenue_report.dart';
import 'package:parking_management/features/reports/presentation/report_pdf.dart';

final _revenue = RevenueReport(
  startDate: DateTime(2026, 1, 1),
  endDate: DateTime(2026, 1, 31),
  total: 150000,
  byDay: [DailyRevenue(date: DateTime(2026, 1, 1), amount: 100000)],
  byCategory: const [
    CategoryRevenue(categoryId: 1, categoryName: 'Car', amount: 100000),
  ],
  byPayment: const [PaymentRevenue(paymentMethod: 'cash', amount: 100000)],
  byLot: const [LotRevenue(lotId: 1, lotName: 'Central', amount: 100000)],
);

void main() {
  test('Success: the report PDF is a valid PDF document', () async {
    final bytes = await buildRevenueReportPdf(
      l10n: await AppLocalizations.delegate.load(defaultLocale),
      revenue: _revenue,
      headline: 'Reportes',
      lotName: 'Central',
      previousTotal: 100000,
      deltaPercent: 50,
    );

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('Failure: a year of days spans pages instead of never ending', () async {
    final start = DateTime(2025);
    final bytes = await buildRevenueReportPdf(
      l10n: await AppLocalizations.delegate.load(defaultLocale),
      headline: 'Reportes',
      revenue: RevenueReport(
        startDate: start,
        endDate: DateTime(2025, 12, 31),
        total: 365,
        byDay: [
          for (var i = 0; i < 365; i++)
            DailyRevenue(date: DateTime(2025, 1, 1 + i), amount: 1),
        ],
        byCategory: const [],
      ),
    );

    final pages = RegExp(r'/Type\s*/Page\b')
        .allMatches(String.fromCharCodes(bytes))
        .length;
    expect(pages, inInclusiveRange(5, 15));
  });

  test('Success: the comparison rows carry the variation and total', () async {
    final rows = reportComparisonRows(
      l10n: await AppLocalizations.delegate.load(defaultLocale),
      previousTotal: 100000,
      deltaPercent: 50,
    );

    expect(rows, hasLength(2));
    expect(rows.first.value, '+50 %');
    expect(rows.last.value, '\$100.000');
  });

  test('Failure: without a previous window there is no comparison', () async {
    final rows = reportComparisonRows(
      l10n: await AppLocalizations.delegate.load(defaultLocale),
    );

    expect(rows, isEmpty);
  });

  test(
    'Security: a zero previous total never yields a division result',
    () async {
      final rows = reportComparisonRows(
        l10n: await AppLocalizations.delegate.load(defaultLocale),
        previousTotal: 0,
        deltaPercent: null,
      );

      expect(rows, isEmpty);
    },
  );

  test(
    'Success: only hours with movement reach the hourly PDF table',
    () async {
      final rows = reportHourlyRows(
        l10n: await AppLocalizations.delegate.load(defaultLocale),
        hourly: const HourlyTraffic(
          hours: [
            HourlyTrafficPoint(hour: 8, entries: 2, exits: 1),
            HourlyTrafficPoint(hour: 9),
          ],
        ),
      );

      expect(rows, hasLength(1));
      expect(rows.single.label, '08:00');
      expect(rows.single.value, '2 entradas · 1 salidas');
    },
  );

  test('Success: the daily chart scales to the best day', () {
    final heights = revenueBarHeights([
      DailyRevenue(date: DateTime(2026, 1, 1), amount: 0),
      DailyRevenue(date: DateTime(2026, 1, 2), amount: 100),
      DailyRevenue(date: DateTime(2026, 1, 3), amount: 50),
    ], height: 68);

    expect(heights, [0, 68, 34]);
  });

  test('Failure: a quiet period has no bars', () {
    expect(
      revenueBarHeights([
        DailyRevenue(date: DateTime(2026, 1, 1), amount: 0),
        DailyRevenue(date: DateTime(2026, 1, 2), amount: 0),
      ]),
      [0, 0],
    );
    expect(revenueBarHeights(const []), isEmpty);
  });

  test('Success: the hourly chart scales to the busiest hour', () {
    final heights = hourlyBarHeights([
      for (var hour = 0; hour < 24; hour++)
        HourlyTrafficPoint(
          hour: hour,
          entries: hour == 8
              ? 10
              : hour == 9
              ? 5
              : 0,
        ),
    ]);

    expect(heights, hasLength(24));
    expect(heights[8], 68);
    expect(heights[9], 34);
    expect(heights[0], 0);
  });

  test('Failure: a quiet day has no traffic bars', () {
    expect(
      hourlyBarHeights([
        for (var hour = 0; hour < 24; hour++) HourlyTrafficPoint(hour: hour),
      ]),
      everyElement(0),
    );
    expect(hourlyBarHeights(const []), isEmpty);
  });

  test('Security: an empty report still produces a readable PDF', () async {
    final bytes = await buildRevenueReportPdf(
      l10n: await AppLocalizations.delegate.load(defaultLocale),
      revenue: RevenueReport(
        startDate: DateTime(2026),
        endDate: DateTime(2026),
        total: 0,
        byDay: const [],
        byCategory: const [],
      ),
      headline: 'Reportes',
    );

    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
