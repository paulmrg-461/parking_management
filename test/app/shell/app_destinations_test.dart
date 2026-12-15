import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/app/shell/app_destinations.dart';
import 'package:parking_management/features/auth/domain/entities/user.dart';

const _operator = User(
  username: 'op',
  displayName: 'Op',
  role: UserRole.operator,
);
const _lotAdmin = User(
  username: 'ana',
  displayName: 'Ana',
  role: UserRole.admin,
);
const _owner = User(
  username: 'root',
  displayName: 'Root',
  role: UserRole.admin,
  isPlatformAdmin: true,
);

List<String> _paths(User user) => [
  for (final destination in destinationsFor(user)) destination.path,
];

void main() {
  test('Success: a platform admin sees lot management and diagnostics', () {
    expect(_paths(_owner), containsAll(['/lots', '/diagnostics', '/users']));
  });

  test('Failure: an operator sees neither lot nor platform sections', () {
    expect(_paths(_operator), isNot(contains('/users')));
    expect(_paths(_operator), isNot(contains('/lots')));
  });

  test('Security: a lot admin keeps its lot sections but no platform ones', () {
    final paths = _paths(_lotAdmin);

    expect(paths, containsAll(['/users', '/settings', '/audit']));
    expect(paths, isNot(contains('/lots')));
    expect(paths, isNot(contains('/diagnostics')));
  });
}
