# ARC-07: Layer-rule test (no infrastructure in application/presentation, no serviceLocator in presentation)

Priority P2 | Size M | Depends on: ARC-01, ARC-02, ARC-03 | Status: todo

## Goal
A plain `flutter test` that fails when architecture rules are broken, so the
cleanup in ARC-01..03 cannot regress.

## Context
No custom_lint/DCM is installed (`pubspec.yaml` has neither). Adding a
dev-dependency analyzer plugin is fragile with the pinned beta SDK, so use a
dependency-free Dart test that scans `lib/` with regular expressions.

## Scope
Touch: new `test/architecture/layer_rules_test.dart`. Out of scope: adding
`custom_lint`, `dart_code_metrics`, or any package.

## Steps
1. Create the test. Read all `lib/features/<f>/<layer>/**/*.dart` files with
   `dart:io`.
2. Rule A: files in `application/` and `presentation/` must not import any
   path containing `/infrastructure/`. (Exception list: none, unless an
   existing violation cannot be fixed; then add its path to an explicit
   `knownViolations` set with a comment, and the test must ALSO fail when an
   entry in the set is no longer a violation, so the set only shrinks.)
3. Rule B: files in `presentation/` must not contain `serviceLocator`.
4. Rule C: files in `presentation/` must not import `domain/repositories/`.
5. Rule D: `domain/` must not import `package:flutter/` (pure Dart) nor
   `infrastructure/`/`application/`/`presentation/`.
6. Run it; for each violation either fix (preferred, small) or add to
   `knownViolations` with the owning task id.
7. Add one line about the test to
   `docs/agent-memory.md` (do not edit AGENTS.md).

## Acceptance criteria
- [ ] `flutter test test/architecture` passes.
- [ ] Temporarily adding `import '../infrastructure/x.dart';` to a presentation
      file makes it fail (verify, then remove your change by editing).
- [ ] `knownViolations` is empty if ARC-01..03 are done.

## Tests to add
The test itself.

## Commands to verify
```bash
flutter test test/architecture
flutter analyze
```

## Pitfalls
- Match both relative (`../infrastructure/`) and package imports.
- `lib/app/` (router, DI) is allowed to import infrastructure; scan only
  `lib/features/**` and `lib/core/**` as described.
