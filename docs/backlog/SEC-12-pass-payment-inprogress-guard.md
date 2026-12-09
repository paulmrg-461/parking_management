# SEC-12: In-progress guard on every monthly-pass mutation

Priority P1 | Size M | Depends on: none | Status: todo

## Goal
Double taps cannot run create/renew/update/delete or payment twice in the
monthly passes cubit.

## Context
`lib/features/monthly_passes/application/monthly_passes_cubit.dart`:
`registerPayment` (line ~262) drops a call when `current.submission.isInProgress`
and keeps one idempotency key per logical attempt. The other mutations go
through `_submit(...)` without that guard (renew at ~line 243 builds a new
period and calls `_repository.update`; `delete(int id)` at ~255). A double
tap on "Renew" can extend the period twice.

## Scope
Touch: the cubit (and `_submit` helper), tests. Out of scope: SQL, UI.

## Steps
1. Test first (bloc_test with a Completer-based fake repository): two
   concurrent `renew(id)` calls hit the repository once; same for `create`,
   `update`, `delete`; a second call after completion works.
2. Move the guard into `_submit` (return `false` immediately when
   `submission.isInProgress`) and keep the explicit check in `registerPayment`
   only if it must run before key generation.
3. Make sure `_submit` still emits success/failure and keeps the error path.

## Acceptance criteria
- [ ] Each mutation is single-flight in tests.
- [ ] Existing cubit tests pass unchanged.

## Tests to add
5 single-flight tests as above.

## Commands to verify
```bash
flutter analyze
flutter test test/features/monthly_passes
```

## Pitfalls
- Renewal should also be idempotent server-side if the pass period is derived
  from "today": check `pass.renewedPeriod()` is based on the pass end date,
  not the clock; if it is clock-based, mention it in your answer (do not fix
  in this task).
