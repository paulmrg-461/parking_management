# SEC-14: PBKDF2 PIN hashing blocks the UI thread on web

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
Offline-PIN hashing/verification does not freeze the web UI.

## Context
`lib/features/auth/infrastructure/pin_hasher.dart` runs PBKDF2-HMAC-SHA256
through Flutter `compute(...)` (lines ~44-50). On web `compute` runs inline,
so the iteration count blocks the main thread at login/unlock (on mobile it
runs in an isolate, commit "hash the offline PIN verifier off the UI thread").
The verifier is used by `local_pin_verifier.dart` (offline unlock).

## Scope
Touch: `pin_hasher.dart`, tests. Out of scope: changing the stored format
`pbkdf2-sha256$iterations$salt$hash` or existing verifiers.

## Steps
1. Measure first: write a test/benchmark that times one hash on the VM and
   record iterations in your answer.
2. Options (choose the simplest that works): (a) chunk the loop and `await
   Future<void>.delayed(Duration.zero)` between chunks on web only
   (`kIsWeb`), keeping results identical; (b) use `SubtleCrypto` via
   `package:web`/`dart:js_interop` on web with a conditional import. Prefer (a).
3. Test first: hash output for fixed salt/iterations equals the existing
   vector on both paths; a long hash yields to the event loop (count microtask
   turns with a `Timer.periodic` or `pumpEventQueue`).
4. Keep verification constant-time compare.

## Acceptance criteria
- [ ] Identical output for existing verifiers (vector test).
- [ ] On web the event loop is released during hashing (test with
      `kIsWeb` seam: inject `bool yieldBetweenChunks`).

## Tests to add
Vector test, yield test, mismatch test.

## Commands to verify
```bash
flutter analyze
flutter test test/features/auth
flutter build web --release
```

## Pitfalls
- Do not lower the iteration count to "fix" speed.
- Do not log the PIN, salt or hash.
