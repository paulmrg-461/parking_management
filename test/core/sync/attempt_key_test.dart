import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/attempt_key.dart';

void main() {
  late AttemptKey keys;

  setUp(() {
    var next = 0;
    keys = AttemptKey(() => 'key-${++next}');
  });

  test('Success: retries of one attempt share the key', () {
    expect(keys.keyFor('a'), 'key-1');
    expect(keys.keyFor('a'), 'key-1');
  });

  test('Failure: another attempt never inherits the key', () {
    keys.keyFor('a');

    expect(keys.keyFor('b'), 'key-2');
    expect(keys.keyFor('a'), 'key-3');
  });

  test('Success: a finished or abandoned attempt starts over', () {
    keys.release(keys.keyFor('a'));
    expect(keys.keyFor('a'), 'key-2');

    keys.clear();
    expect(keys.keyFor('a'), 'key-3');
  });

  test('Security: a late answer does not drop the current key', () {
    final old = keys.keyFor('a');
    final current = keys.keyFor('b');

    keys.release(old);

    expect(keys.keyFor('b'), current);
  });

  test('Success: the default keys are unguessable client refs', () {
    expect(AttemptKey().keyFor('a'), matches(RegExp(r'^\d+-[0-9a-f]{32}$')));
  });
}
