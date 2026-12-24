import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/reports/application/reports_cubit.dart';
import 'package:parking_management/features/reports/domain/entities/forecast_backtest.dart';
import 'package:parking_management/features/reports/domain/entities/hourly_traffic.dart';
import 'package:parking_management/features/reports/domain/entities/occupancy_report.dart';
import 'package:parking_management/features/reports/domain/entities/online_payment_report.dart';
import 'package:parking_management/features/reports/domain/entities/period_comparison.dart';
import 'package:parking_management/features/reports/domain/entities/reservation_report.dart';
import 'package:parking_management/features/reports/domain/entities/revenue_report.dart';
import 'package:parking_management/features/reports/domain/entities/whatsapp_report.dart';
import 'package:parking_management/features/reports/domain/repositories/report_repository.dart';

import '../../../helpers/gate.dart';

class _GatedRepository implements ReportRepository {
  final reads = Gate();
  final comparisons = Gate();

  @override
  Future<RevenueReport> getRevenueReport({
    required DateTime startDate,
    required DateTime endDate,
    bool allLots = false,
  }) async => RevenueReport(
    startDate: startDate,
    endDate: endDate,
    total: startDate.month,
    byDay: const [],
    byCategory: const [],
  );

  @override
  Future<OccupancyReport> getOccupancyReport() async {
    await reads.pass();
    return const OccupancyReport(totalOpen: 0, byCategory: []);
  }

  @override
  Future<PeriodComparison> getPeriodComparison({int months = 6}) async {
    await comparisons.pass();
    return PeriodComparison.fromJson({'months': months, 'buckets': const []});
  }

  @override
  Future<WhatsappReport> getWhatsappReport({
    required DateTime startDate,
    required DateTime endDate,
  }) async => WhatsappReport.empty;

  @override
  Future<ForecastBacktest> getForecastBacktest({int weeks = 4}) async =>
      ForecastBacktest.empty;

  @override
  Future<ReservationReport> getReservationReport({
    required DateTime startDate,
    required DateTime endDate,
  }) async => ReservationReport.empty;

  @override
  Future<HourlyTraffic> getHourlyTraffic({
    required DateTime startDate,
    required DateTime endDate,
  }) async => HourlyTraffic.empty;

  @override
  Future<OnlinePaymentReport> getOnlinePayments({
    required DateTime startDate,
    required DateTime endDate,
  }) async => OnlinePaymentReport.empty;
}

void main() {
  late _GatedRepository repository;
  late ReportsCubit cubit;

  setUp(() {
    repository = _GatedRepository();
    cubit = ReportsCubit(repository);
  });

  tearDown(() => cubit.close());

  Future<void> load(int month) => cubit.loadReports(
    startDate: DateTime(2026, month),
    endDate: DateTime(2026, month, 28),
  );

  test('Failure: a slow older range never replaces the newer report', () async {
    repository.reads.hold();
    final older = load(10);
    final newer = load(11);
    await pumpEventQueue();
    repository.reads.release(1);
    await newer;
    repository.reads.release();
    await older;

    expect((cubit.state as ReportsLoaded).revenue.total, 11);
  });

  test(
    'Failure: a slow older comparison never replaces the newer one',
    () async {
      await load(11);
      repository.comparisons.hold();
      final older = cubit.loadComparison(months: 12);
      final newer = cubit.loadComparison(months: 6);
      await pumpEventQueue();
      repository.comparisons.release(1);
      await newer;
      repository.comparisons.release();
      await older;

      expect((cubit.state as ReportsLoaded).comparisonMonths, 6);
    },
  );
}
