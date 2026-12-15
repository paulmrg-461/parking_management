import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';
import 'package:parking_management/features/lots/domain/entities/parking_lot.dart';
import 'package:parking_management/features/users/application/user_access_policy.dart';

const _lotAdmin = User(
  id: 2,
  username: 'ana',
  displayName: 'Ana',
  role: UserRole.admin,
);
const _owner = User(
  id: 1,
  username: 'root',
  displayName: 'Root',
  role: UserRole.admin,
  isPlatformAdmin: true,
);
const _lots = [
  ParkingLot(id: 1, code: 'A', name: 'Norte', role: 'admin'),
  ParkingLot(id: 2, code: 'B', name: 'Sur'),
];

void main() {
  group('assignableLots', () {
    test('Success: a platform admin may assign any of its lots', () {
      expect(assignableLots(_lots, _owner), _lots);
    });

    test('Failure: no caller means no lot', () {
      expect(assignableLots(_lots, null), isEmpty);
    });

    test('Security: a lot admin assigns only the lots it administers', () {
      expect(assignableLots(_lots, _lotAdmin).map((lot) => lot.id), [1]);
    });
  });

  group('canDeleteUsers', () {
    test('Success: platform admins delete accounts', () {
      expect(canDeleteUsers(_owner), isTrue);
    });

    test('Failure: without a session nothing is deletable', () {
      expect(canDeleteUsers(null), isFalse);
    });

    test('Security: a lot admin cannot delete accounts', () {
      expect(canDeleteUsers(_lotAdmin), isFalse);
    });
  });
}
