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

  group('several attempts', () {
    late DateTime now;
    late AttemptKeys many;

    setUp(() {
      var next = 0;
      now = DateTime.utc(2026);
      many = AttemptKeys(
        newKey: () => 'key-${++next}',
        maxAge: const Duration(minutes: 10),
        clock: () => now,
      );
    });

    test('Success: each one keeps its key while others run', () {
      expect(many.keyFor('a'), 'key-1');
      expect(many.keyFor('b'), 'key-2');
      expect(many.keyFor('a'), 'key-1');
    });

    test('Success: releasing one leaves the others', () {
      many
        ..keyFor('a')
        ..keyFor('b')
        ..release('a');

      expect(many.keyFor('a'), 'key-3');
      expect(many.keyFor('b'), 'key-2');
    });

    test('Success: the keys about one thing, latest first', () {
      many
        ..keyFor('a', about: 'plate')
        ..keyFor('b', about: 'other')
        ..keyFor('c', about: 'plate');

      expect(many.keysAbout('plate'), ['key-3', 'key-1']);

      many.releaseAbout('plate');
      expect(many.keysAbout('plate'), isEmpty);
      expect(many.keysAbout('other'), ['key-2']);
    });

    test('Security: an expired key is not told either', () {
      many.keyFor('a', about: 'plate');
      now = now.add(const Duration(minutes: 11));

      expect(many.keysAbout('plate'), isEmpty);
    });

    test('Security: a key is not lent after its maximum age', () {
      many.keyFor('a');
      now = now.add(const Duration(minutes: 10));
      expect(many.keyFor('a'), 'key-1');

      now = now.add(const Duration(seconds: 1));
      expect(many.keyFor('a'), 'key-2');
    });
  });
}
