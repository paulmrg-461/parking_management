import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/notifications/application/notifications_cubit.dart';
import 'package:parking_management/features/notifications/domain/entities/app_notification.dart';

import '../../../helpers/fake_notification_repository.dart';
import '../../../helpers/gate.dart';

AppNotification _notification(int id) => AppNotification(
  id: id,
  type: 'check_in',
  title: 'Entry $id',
  body: 'Registered',
  createdAt: DateTime.utc(2026, 10, 23, 12, id),
);

class _GatedRepository extends FakeNotificationRepository {
  _GatedRepository() : super(items: [_notification(1), _notification(2)]);

  final reads = Gate();
  final writes = Gate();

  @override
  Future<List<AppNotification>> load({int limit = 100}) async {
    final rows = await super.load(limit: limit);
    await reads.pass();
    return rows;
  }

  @override
  Future<int> markRead({List<int>? ids}) async {
    await writes.pass();
    return super.markRead(ids: ids);
  }
}

void main() {
  late _GatedRepository repository;
  late NotificationsCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = NotificationsCubit(repository);
    await cubit.start(1);
  });

  tearDown(() async {
    await cubit.close();
    await repository.dispose();
  });

  List<int> ids() => [for (final item in cubit.state.items) item.id];

  test('Failure: a failed mark as read keeps what arrived meanwhile', () async {
    repository.writes.hold();
    final marking = cubit.markAllRead();
    repository.incoming.add(_notification(3));
    await pumpEventQueue();
    repository.writes.fail(const NetworkFailure('offline'));
    await marking;

    expect(ids(), [3, 1, 2]);
    expect(cubit.state.unreadCount, 3);
  });

  test('Failure: a failed mark only reverts its own notification', () async {
    repository.writes.hold();
    final first = cubit.markRead(1);
    final second = cubit.markRead(2);
    await pumpEventQueue();
    repository.writes.release(1);
    await second;
    repository.writes.fail(const NetworkFailure('offline'));
    await first;

    expect(cubit.state.items.map((item) => item.isRead), [false, true]);
  });

  test(
    'Failure: a reload keeps what arrived or was read while it ran',
    () async {
      repository.reads.hold();
      final loading = cubit.load();
      await pumpEventQueue();
      repository.incoming.add(_notification(3));
      await cubit.markRead(1);
      repository.reads.release();
      await loading;

      expect(ids(), [3, 1, 2]);
      expect(cubit.state.unreadCount, 2);
    },
  );
}
