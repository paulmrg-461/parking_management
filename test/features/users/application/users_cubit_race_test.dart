import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/users/application/users_cubit.dart';
import 'package:parking_management/features/users/domain/commands/create_user_command.dart';

import '../../../helpers/fake_user_repository.dart';
import '../../../helpers/gate.dart';

const _ana = User(
  id: 1,
  username: 'ana',
  displayName: 'Ana',
  role: UserRole.admin,
);

const _command = CreateUserCommand(
  username: 'op',
  displayName: 'Op',
  role: UserRole.operator,
  pin: '123456',
);

class _GatedRepository extends FakeUserRepository {
  _GatedRepository() : super(const [_ana]);

  final writes = Gate();
  Failure? listError;
  int createCalls = 0;

  @override
  Future<List<User>> list() async =>
      listError == null ? await super.list() : throw listError!;

  @override
  Future<User> create(CreateUserCommand command) async {
    createCalls++;
    await writes.pass();
    return super.create(command);
  }
}

void main() {
  late _GatedRepository repository;
  late UsersCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = UsersCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  UsersLoaded loaded() => cubit.state as UsersLoaded;

  test(
    'Failure: a failed refresh never reports the creation as failed',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.create(_command);

      expect(repository.createCalls, 1);
      expect(cubit.state, const UsersLoaded([_ana]));
    },
  );

  test('Failure: saved changes are shown without the refresh', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.toggleActive(_ana);
    expect(loaded().users.single.isActive, isFalse);
    expect(loaded().submission, const SubmissionIdle());

    await cubit.delete(_ana);
    expect(loaded().users, isEmpty);
  });

  test(
    'Security: a double tap creates one user, even across a refresh',
    () async {
      repository.writes.hold();
      final first = cubit.create(_command);
      final second = cubit.create(_command);
      await cubit.load();
      final third = cubit.create(_command);
      await pumpEventQueue();
      while (repository.writes.waiting > 0) {
        repository.writes.release();
      }
      await Future.wait([first, second, third]);

      expect(repository.createCalls, 1);
    },
  );
}
