# ARC-06: Enable discarded_futures, cancel_subscriptions, close_sinks

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
Turn on three lints that catch leaks and forgotten futures, with zero new
analyzer warnings.

## Context
`analysis_options.yaml` `linter.rules` currently lists only: `prefer_const_constructors`,
`prefer_relative_imports`, `avoid_dynamic_calls`, `unawaited_futures`,
`use_build_context_synchronously` (plus `flutter_lints`). Missing:
`discarded_futures`, `cancel_subscriptions`, `close_sinks`.

## Scope
Touch: `analysis_options.yaml`, and the `lib/` files the new lints flag.
Out of scope: other lints, `dart fix`, test files (they may keep ignores via
`analyzer.exclude` is NOT allowed: fix or locally justify).

## Steps
1. Enable ONE lint at a time. Add `cancel_subscriptions` first, run
   `flutter analyze`, count findings.
2. Fix each finding by hand: store the `StreamSubscription` in a field and
   `cancel()` it in `close()`/`dispose()`. Do not silence with
   `// ignore:` unless the stream is a process-lifetime singleton; then add a
   one-line reason.
3. Repeat for `close_sinks` (close `StreamController`/`Sink` in `close()`).
4. Repeat for `discarded_futures` (a non-async function that calls a Future and
   drops it). Fix with `await` in an async function, or wrap intentionally
   fire-and-forget calls in `unawaited(...)` from `dart:async`. If the count
   exceeds ~60, fix per feature folder across several commits.
5. Commit after each lint.

## Acceptance criteria
- [ ] The 3 lints appear in `analysis_options.yaml`.
- [ ] `flutter analyze` shows 0 errors/warnings (SDK deprecation infos are OK).
- [ ] Whole test suite still passes.

## Tests to add
None new; if a fix changes lifecycle behavior (cancel on close), add a cubit
test that the subscription stops after `close()`.

## Commands to verify
```bash
flutter analyze
flutter test
```

## Pitfalls
- NEVER run `dart fix --apply`.
- `unawaited` hides failures: only use it for UI side effects (haptics,
  analytics) and keep error handling inside the callee.
- Do not cancel a subscription that a parent owns.
