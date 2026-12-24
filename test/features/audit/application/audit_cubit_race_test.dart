import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/audit/application/audit_cubit.dart';
import 'package:parking_management/features/audit/domain/entities/audit_entry.dart';

import '../../../helpers/fake_audit_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeAuditRepository {
  final reads = Gate();

  @override
  Future<List<AuditEntry>> list({
    int limit = 100,
    DateTime? from,
    DateTime? to,
    String? table,
    String? actor,
    String? search,
  }) async {
    await super.list(table: table, actor: actor, search: search);
    await reads.pass();
    return [sampleAudit(table: table ?? 'all')];
  }
}

void main() {
  late _GatedRepository repository;
  late AuditCubit cubit;

  setUp(() {
    repository = _GatedRepository()..reads.hold();
    cubit = AuditCubit(repository);
  });

  tearDown(() => cubit.close());

  test('Failure: a slow older filter never replaces the newer one', () async {
    final older = cubit.load(table: 'tariffs');
    final newer = cubit.load(table: 'users');
    await pumpEventQueue();
    repository.reads.release(1);
    await newer;
    repository.reads.release();
    await older;

    final state = cubit.state as AuditLoaded;
    expect(state.table, 'users');
    expect(state.entries.single.tableName, 'users');
  });

  test('Failure: two quick filters are both applied', () async {
    final first = cubit.load(table: 'tariffs');
    final second = cubit.load(actor: 'admin');
    await pumpEventQueue();
    while (repository.reads.waiting > 0) {
      repository.reads.release();
    }
    await Future.wait([first, second]);

    expect(repository.lastTable, 'tariffs');
    expect(repository.lastActor, 'admin');
  });
}
