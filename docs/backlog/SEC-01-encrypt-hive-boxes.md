# SEC-01: Encrypt sensitive Hive boxes

Priority P1 | Size L (split into 3 commits) | Depends on: none | Status: todo

## Goal
Local Hive boxes that hold plates, amounts, sessions and notifications are
encrypted at rest with `HiveAesCipher`; the key lives in secure storage;
existing plain boxes are migrated without data loss.

## Context
Boxes are opened in ~12 places with plain `Hive.openBox` (verified):
`sync_outbox` (`lib/core/sync/sync_outbox.dart:85`, holds queued check-ins/outs
with plates and amounts), `vehicle_history`
(`vehicle_history_local_data_source.dart`), `notifications`, `auth`
(`auth_local_data_source.dart`), `vehicles`, `monthly_passes`, `categories`,
`tariffs`, settings + logo, pending photos
(`lib/core/sync/hive_pending_photo_storage.dart`), plus `preferences` and
`cache` in `lib/core/storage/hive_key_value_store.dart`. A lost or rooted
device exposes everything. `flutter_secure_storage` is already a dependency
(`lib/core/storage/token_store.dart`, `lib/app/di/injection.dart` line ~88
explains the web limitation).

## Scope
Touch: a new `lib/core/storage/hive_encryption.dart` (key provider + one
`openEncryptedBox<T>(name)` helper + migration), every `Hive.openBox` call
listed above, DI, tests. Out of scope: encrypting Supabase session storage
(already secure), key rotation UI.

## Steps
1. Test first (`test/core/storage/hive_encryption_test.dart`, use a temp dir
   via `Hive.init`): (a) key is generated once with `Hive.generateSecureKey()`,
   stored base64 in secure storage, and returned on the next call; (b) a box
   written by the plain path is readable after migration; (c) a wrong key
   fails closed (data not leaked; box recreated empty is NOT silent: surface a
   typed error and log).
2. Implement `HiveKeyProvider` (port) + secure-storage adapter + in-memory fake
   for tests.
3. Implement `openEncryptedBox<T>(name)`: if `<name>.hive` is plain (open
   without cipher succeeds) read all entries, close, `Hive.deleteBoxFromDisk`,
   reopen with `HiveAesCipher(key)`, write entries back; store a marker
   (`encryption_v1` in `preferences`) so migration runs once. Do it for lazy and
   normal boxes as the code uses them.
4. NEVER delete a plain box before the encrypted copy is verified (re-open and
   compare lengths).
5. Replace each `Hive.openBox` call, one feature per commit.
6. Outbox must keep FIFO order and idempotency refs after migration (test).
7. Document in `docs/agent-memory.md` and `docs/runbook-secrets.md`
   (device data at rest; key loss means the outbox is unrecoverable, so warn
   before logout when entries are pending: that guard already exists).

## Acceptance criteria
- [ ] `grep -rn "Hive.openBox" lib` shows only the helper.
- [ ] Migration test: pre-existing plain data survives; second run is a no-op.
- [ ] Outbox replays after migration in order.
- [ ] Android: key in Keystore via secure storage. Web: documented as
      best-effort (secure storage on web is not hardware-backed).

## Tests to add
Key provider, migration (success, partial failure, wrong key), outbox order.

## Commands to verify
```bash
flutter analyze
flutter test test/core test/features/auth test/features/vehicle_history test/features/notifications
flutter test integration_test/app_flow_test.dart -d linux
```

## Pitfalls
- Do not log keys or box contents.
- Hive adapters must be registered before opening (`Hive.registerAdapters()`
  in `lib/main.dart`).
- A failed migration must keep the old plain box intact.
- Do not store the key in Hive itself.
