import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/pricing/application/price_quote_cubit.dart';
import 'package:parking_management/features/pricing/application/pricing_cubit.dart';
import 'package:parking_management/features/pricing/application/pricing_simulation_cubit.dart';
import 'package:parking_management/features/pricing/domain/entities/price_quote.dart';
import 'package:parking_management/features/pricing/domain/entities/pricing_rule.dart';
import 'package:parking_management/features/pricing/domain/entities/pricing_simulation.dart';

import '../../../helpers/fake_pricing_repository.dart';
import '../../../helpers/gate.dart';

const _draft = PricingRuleDraft(name: 'Noche', surchargeAmount: 500);

class _GatedRepository extends FakePricingRepository {
  final reads = Gate();
  final writes = Gate();
  int saveCalls = 0;

  @override
  Future<List<PricingRule>> listRules() async {
    final rows = await super.listRules();
    await reads.pass();
    return rows;
  }

  @override
  Future<PricingRule> saveRule(PricingRuleDraft draft) async {
    saveCalls++;
    await writes.pass();
    return super.saveRule(draft);
  }

  @override
  Future<PricingSimulation> simulate({
    required int days,
    List<PricingRuleDraft>? candidates,
  }) async {
    await reads.pass();
    return PricingSimulation(days: days);
  }
}

class _GatedQuotes extends FakePriceQuoteRepository {
  final reads = Gate();

  @override
  Future<PriceQuote> quote(int categoryId) async {
    await super.quote(categoryId);
    await reads.pass();
    return PriceQuote(
      enabled: true,
      categoryId: categoryId,
      hourlyCurrent: categoryId * 1000,
    );
  }
}

void main() {
  late _GatedRepository repository;
  late PricingCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = PricingCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  PricingLoaded loaded() => cubit.state as PricingLoaded;
  List<int> ids() => [for (final rule in loaded().rules) rule.id];

  test('Security: a double tap creates one rule', () async {
    repository.writes.hold();
    final first = cubit.saveRule(_draft);
    final second = cubit.saveRule(_draft);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.saveCalls, 1);
  });

  test('Failure: a saved rule is listed without the refresh', () async {
    repository.loadError = const NetworkFailure('offline');

    await cubit.saveRule(_draft);

    expect(ids(), [1, 9]);
  });

  test('Failure: a refresh older than a delete never brings it back', () async {
    repository.reads.hold();
    final saving = cubit.saveRule(_draft);
    await pumpEventQueue();
    final deleting = cubit.deleteRule(1);
    await pumpEventQueue();
    repository.reads.release(1);
    await deleting;
    repository.reads.release();
    await saving;

    expect(ids(), [9]);
  });

  test(
    'Failure: a slow older simulation never replaces the newer one',
    () async {
      final simulation = PricingSimulationCubit(repository);
      addTearDown(simulation.close);
      repository.reads.hold();
      final older = simulation.run(days: 30);
      final newer = simulation.run(days: 7);
      await pumpEventQueue();
      repository.reads.release(1);
      await newer;
      repository.reads.release();
      await older;

      expect((simulation.state as SimulationDone).result.days, 7);
    },
  );

  test('Failure: a slow quote never shows the price of another category', () {
    fakeAsync((async) {
      final quotes = _GatedQuotes();
      final quote = PriceQuoteCubit(quotes);
      quotes.reads.hold();
      unawaited(quote.load(1));
      unawaited(quote.load(2));
      async.flushMicrotasks();
      quotes.reads.release(1);
      async.flushMicrotasks();
      quotes.reads.release();
      async.flushMicrotasks();

      expect((quote.state as PriceQuoteReady).quote.categoryId, 2);
      expect(async.periodicTimerCount, 1);

      // A minute refresh of the old category lands after the switch.
      async.elapse(const Duration(seconds: 60));
      unawaited(quote.load(3));
      async.flushMicrotasks();
      quotes.reads.release(1);
      async.flushMicrotasks();
      quotes.reads.release();
      async.flushMicrotasks();
      expect((quote.state as PriceQuoteReady).quote.categoryId, 3);
      unawaited(quote.close());
    });
  });

  test('Security: closing during a quote leaves no timer behind', () {
    fakeAsync((async) {
      final quotes = _GatedQuotes();
      final quote = PriceQuoteCubit(quotes);
      quotes.reads.hold();
      unawaited(quote.load(1));
      async.flushMicrotasks();
      unawaited(quote.close());
      quotes.reads.release();
      async.flushMicrotasks();

      expect(async.periodicTimerCount, 0);
    });
  });
}
