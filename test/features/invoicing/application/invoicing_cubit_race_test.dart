import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/invoicing/application/invoicing_cubit.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_customer.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_resolution.dart';

import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/gate.dart';

FiscalDocument _document(
  int id, [
  FiscalStatus status = FiscalStatus.pending,
]) => FiscalDocument(
  id: id,
  docType: FiscalDocType.pos,
  fullNumber: 'SETP$id',
  status: status,
);

FiscalResolution _resolution(int id) => FiscalResolution(
  id: id,
  docType: FiscalDocType.pos,
  resolutionNumber: '1876000000$id',
  prefix: 'R$id',
  rangeFrom: 1,
  rangeTo: 5000,
  validFrom: DateTime(2026, 1, 1),
  validTo: DateTime(2027, 1, 1),
);

/// Two documents per page, honouring the filter and the offset.
class _GatedRepository extends FakeInvoicingRepository {
  _GatedRepository()
    : super(
        documents: [
          _document(1),
          _document(2),
          _document(3, FiscalStatus.accepted),
          _document(4, FiscalStatus.accepted),
          _document(5, FiscalStatus.accepted),
          _document(6),
        ],
      );

  final reads = Gate();
  final writes = Gate();

  @override
  Future<PagedResult<FiscalDocument>> documents({
    FiscalStatus? status,
    int limit = 50,
    int offset = 0,
  }) async {
    final all = await super.documents(status: status);
    await reads.pass();
    return PagedResult(
      all.items.skip(offset).take(2).toList(),
      total: all.items.length,
    );
  }

  @override
  Future<FiscalDocSummary> requestCreditNote(int id, String reason) async {
    final result = await super.requestCreditNote(id, reason);
    await writes.pass();
    return result;
  }

  @override
  Future<FiscalDocSummary> retry(int id, {FiscalCustomer? customer}) async {
    final result = await super.retry(id, customer: customer);
    await writes.pass();
    return result;
  }
}

void main() {
  late _GatedRepository repository;
  late InvoicingCubit cubit;
  late List<Submission> outcomes;

  setUp(() async {
    repository = _GatedRepository();
    cubit = InvoicingCubit(repository);
    await cubit.load();
    outcomes = [];
    Submission previous = const SubmissionIdle();
    cubit.stream.listen((state) {
      if (state is InvoicingLoaded && state.submission != previous) {
        previous = state.submission;
        if (!previous.isInProgress) {
          outcomes.add(previous);
        }
      }
    });
  });

  tearDown(() => cubit.close());

  InvoicingLoaded loaded() => cubit.state as InvoicingLoaded;
  List<int> ids() => [for (final document in loaded().documents) document.id];

  for (final (name, action) in <(String, Future<void> Function())>[
    ('credit note', () => cubit.requestCreditNote(1, 'Cliente errado')),
    ('retry', () => cubit.retry(1)),
    ('resolution', () => cubit.saveResolution(_resolution(2))),
  ]) {
    test(
      'Failure: a failed refresh never reports the $name as failed',
      () async {
        repository.loadError = const NetworkFailure('offline');

        await action();
        await pumpEventQueue();

        expect(outcomes.single, isA<SubmissionSucceeded>());
        expect(ids(), [1, 2]);
      },
    );
  }

  test(
    'Failure: a saved resolution is listed even without the refresh',
    () async {
      repository.loadError = const NetworkFailure('offline');

      await cubit.saveResolution(_resolution(2));

      expect(loaded().resolutions.map((item) => item.id), [1, 2]);
    },
  );

  test('Security: a double tap requests one credit note', () async {
    repository.writes.hold();
    final first = cubit.requestCreditNote(1, 'Cliente errado');
    final second = cubit.requestCreditNote(1, 'Cliente errado');
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);
    await pumpEventQueue();

    expect(repository.creditCalls, 1);
    expect(outcomes, hasLength(1));
  });

  test('Security: a double tap on load more appends the page once', () async {
    repository.reads.hold();
    final first = cubit.loadMore();
    final second = cubit.loadMore();
    await pumpEventQueue();
    while (repository.reads.waiting > 0) {
      repository.reads.release();
    }
    await Future.wait([first, second]);

    expect(ids(), [1, 2, 3, 4]);
  });

  test(
    'Failure: a page of the old filter is not added to the new one',
    () async {
      repository.reads.hold();
      final more = cubit.loadMore();
      final filter = cubit.filterBy(FiscalStatus.accepted);
      await pumpEventQueue();
      repository.reads.release(1);
      await filter;
      expect(ids(), [3, 4]);

      repository.reads.release();
      await more;

      expect(ids(), [3, 4]);
      expect(loaded().statusFilter, FiscalStatus.accepted);
      expect(loaded().total, 3);

      repository.reads.open();
      await cubit.loadMore();
      expect(ids(), [3, 4, 5], reason: 'paging works again');
    },
  );

  test('Failure: a slow older filter never replaces the newer one', () async {
    repository.reads.hold();
    final older = cubit.filterBy(FiscalStatus.accepted);
    final newer = cubit.filterBy(FiscalStatus.pending);
    await pumpEventQueue();
    repository.reads.release(1);
    await newer;
    repository.reads.release();
    await older;

    expect(loaded().statusFilter, FiscalStatus.pending);
    expect(ids(), [1, 2]);
  });

  test('Failure: a filter tapped during a write survives it', () async {
    repository.writes.hold();
    final writing = cubit.retry(1);
    await pumpEventQueue();
    repository.reads.hold();
    final filter = cubit.filterBy(FiscalStatus.accepted);
    await pumpEventQueue();
    repository.writes.release();
    await pumpEventQueue();
    while (repository.reads.waiting > 0) {
      repository.reads.release();
    }
    await Future.wait([writing, filter]);

    expect(loaded().statusFilter, FiscalStatus.accepted);
    expect(ids(), [3, 4]);
    expect(loaded().submission, isA<SubmissionSucceeded>());
  });
}
