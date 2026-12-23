import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/auth/infrastructure/local_pin_verifier.dart';
import 'package:parking_management/features/auth/infrastructure/pin_hasher.dart';

class _MemoryStore implements PinVerifierStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;

  @override
  Future<void> delete() async => value = null;
}

void main() {
  const hasher = PinHasher(iterations: 1000);

  group('PinHasher', () {
    test('Success: the right PIN verifies against its encoded hash', () {
      final encoded = hasher.hash('123456');

      expect(encoded, startsWith(r'pbkdf2-sha256$1000$'));
      expect(hasher.verify('123456', encoded), isTrue);
    });

    test('Failure: a wrong PIN or a malformed hash never verifies', () {
      final encoded = hasher.hash('123456');

      expect(hasher.verify('123457', encoded), isFalse);
      expect(hasher.verify('123456', 'garbage'), isFalse);
      expect(hasher.verify('123456', r'pbkdf2-sha256$x$a$b'), isFalse);
      expect(hasher.verify('123456', r'md5$1$a$b'), isFalse);
    });

    test('Security: a random salt per hash; the PIN never appears', () {
      final first = hasher.hash('123456');
      final second = hasher.hash('123456');

      expect(first, isNot(second));
      expect(first, isNot(contains('123456')));
    });

    test('Success: matches reference PBKDF2-HMAC-SHA256 vectors', () {
      // RFC 7914 §11: password "passwd", salt "salt", c = 1 (first 32 bytes).
      const rfc =
          r'pbkdf2-sha256$1$c2FsdA==$VawEblbjCJ/sFpHCJUS2BflBhSFt3gRl5oudV8INrLw=';
      // Python hashlib.pbkdf2_hmac('sha256', b'123456', b'salt', 4096, 32).
      const iterated =
          r'pbkdf2-sha256$4096$c2FsdA==$4gltZ9YCj3q6v2Z8QhN3ihV4MFAfQ1HmlzQtV7s0v6k=';

      expect(hasher.verify('passwd', rfc), isTrue);
      expect(hasher.verify('123456', iterated), isTrue);
    });
  });

  group('PinHasher without isolates (web)', () {
    const web = PinHasher(iterations: 1000, cooperative: true);

    test('Success: both paths accept each other\'s hashes', () async {
      final sliced = await web.hashInBackground('123456');

      expect(hasher.verify('123456', sliced), isTrue);
      expect(
        await web.verifyInBackground('123456', hasher.hash('123456')),
        isTrue,
      );
    });

    test('Success: a long hash lets the event loop run', () async {
      const slow = PinHasher(iterations: 60000, cooperative: true);
      var turns = 0;
      final timer = Timer.periodic(Duration.zero, (_) => turns++);

      await slow.hashInBackground('123456');
      timer.cancel();

      expect(turns, greaterThan(1));
    });

    test('Security: a wrong PIN or a malformed hash never verifies', () async {
      final encoded = hasher.hash('123456');

      expect(await web.verifyInBackground('123457', encoded), isFalse);
      expect(await web.verifyInBackground('123456', 'garbage'), isFalse);
      expect(
        await web.verifyInBackground('123456', r'pbkdf2-sha256$10$%%$%%'),
        isFalse,
      );
    });
  });

  group('LocalPinVerifier', () {
    late _MemoryStore store;
    late LocalPinVerifier pins;

    setUp(() {
      store = _MemoryStore();
      pins = LocalPinVerifier(store, hasher);
    });

    test('Success: remembers the last login and verifies it offline', () async {
      await pins.remember('Juan', '123456');

      expect(await pins.verify('juan', '123456'), isTrue);
      expect(await pins.verify('juan', '000000'), isFalse);
    });

    test('Failure: nothing stored means "cannot tell" (null)', () async {
      expect(await pins.verify('juan', '123456'), isNull);
    });

    test('Security: wrong attempts are counted across restarts', () async {
      await pins.remember('juan', '123456');
      expect(await pins.verify('juan', '000000'), isFalse);
      expect(await pins.verify('juan', '111111'), isFalse);

      // A new instance over the same store (app restarted) keeps the count.
      final restarted = LocalPinVerifier(store, hasher);
      expect(await restarted.verify('juan', '222222'), isFalse);
      expect(await restarted.verify('juan', '333333'), isFalse);
      expect(await restarted.verify('juan', '444444'), isFalse);

      // Fifth failure erases the verifier: offline unlock is gone.
      expect(store.value, isNull);
      expect(await restarted.verify('juan', '123456'), isNull);
    });

    test('Success: a correct PIN resets the failure counter', () async {
      await pins.remember('juan', '123456');
      for (var i = 0; i < 4; i++) {
        expect(await pins.verify('juan', '000000'), isFalse);
      }
      expect(await pins.verify('juan', '123456'), isTrue);
      expect(await pins.verify('juan', '000000'), isFalse);
      expect(await pins.verify('juan', '123456'), isTrue);
    });

    test('Security: another user\'s verifier never unlocks', () async {
      await pins.remember('ana', '123456');

      expect(await pins.verify('juan', '123456'), isNull);

      await pins.forget();
      expect(store.value, isNull);
    });
  });
}
