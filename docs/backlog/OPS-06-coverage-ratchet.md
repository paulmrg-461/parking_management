# OPS-06: Run the coverage ratchet and fix it

Priority P1 | Size M | Depends on: none | Status: todo

## Goal
`dart run tool/check_coverage.dart` passes (and floors are raised when the
measured numbers are higher).

## Context
`tool/check_coverage.dart` enforces floors: global 79.0; layers
`application/` 90.0, `domain/` 54.0, `infrastructure/` 40.0. It must run
after `flutter test --coverage` (reads `coverage/lcov.info`). It has not been
run since the latest batches (many new files). `docs/agent-memory.md` quotes
79.1 global, 90.2 application, 63.0 domain, 48.0 infrastructure.

## Scope
Touch: new tests under `test/`; `tool/check_coverage.dart` floors (only upward);
`docs/agent-memory.md` numbers. Out of scope: lowering a floor (forbidden).

## Steps
1. `flutter test --coverage` (slow, a few minutes), then
   `dart run tool/check_coverage.dart`. Save the output in your answer.
2. If a floor fails: list files with the lowest coverage in the failing layer
   (parse `coverage/lcov.info`: `SF:` lines with `LF:`/`LH:`), pick the
   largest uncovered files, write tests (success, failure, security) for
   them. Prefer new cubits/use cases from the 2026-12 batches (e.g.
   `EffectiveRoleCubit`, lot features).
3. Re-run until green.
4. If numbers exceed the floors by more than 1 point, raise the floors to the
   measured value rounded down (ratchet).

## Acceptance criteria
- [ ] The checker exits 0.
- [ ] No floor lowered; no test skipped or deleted.

## Tests to add
As needed for step 2.

## Commands to verify
```bash
flutter test --coverage
dart run tool/check_coverage.dart
```

## Pitfalls
- Do not add `// coverage:ignore` to dodge the ratchet.
- Generated files (`*.g.dart`) are excluded by the tool already.
