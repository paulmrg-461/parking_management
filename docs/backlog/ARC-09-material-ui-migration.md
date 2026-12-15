# ARC-09: Migrate `package:flutter/material.dart` to `material_ui`

Priority P3 | Size L | Depends on: a spike | Status: blocked: `material_ui` is not a dependency; needs a spike and human OK

## Goal
Remove the ~370 deprecation infos caused by importing Material from the
framework, in a controlled, per-folder migration.

## Context
`pubspec.yaml` has no `material_ui`. 260 files import
`package:flutter/material.dart`. `flutter analyze` shows only SDK deprecation
infos (the pinned beta). An earlier `dart fix --apply` broke imports, so bulk
automation is forbidden.

## Scope
Touch: `pubspec.yaml`, then files one feature folder at a time.
Out of scope: behavior changes.

## Steps
1. SPIKE (no commit to main work): `flutter pub add material_ui` on a scratch
   branch, read the package README for the exact import and the list of moved
   symbols, and write what you found in your answer. STOP and ask the human to
   confirm before continuing.
2. Add the dependency in its own commit (`chore(deps): add material_ui`).
3. Migrate ONE small folder (e.g. `lib/core/widgets`) by hand with
   find-and-replace of the import line only; run `flutter analyze` and the
   folder's tests; commit.
4. Repeat per feature folder; never more than one folder per commit.
5. When infos reach 0 for Material, update the Gatekeeper note in AGENTS.md
   section 6 (only if the human agrees).

## Acceptance criteria
- [ ] Dependency added with the human's approval.
- [ ] Each migrated folder: analyzer clean + tests green.
- [ ] Final `flutter analyze` has no Material deprecation info.

## Tests to add
None (mechanical); keep existing tests green.

## Commands to verify
```bash
flutter pub get
flutter analyze
flutter test
```

## Pitfalls
- NEVER `dart fix --apply`.
- Mixed imports (both packages) in one file can create ambiguous-name errors:
  migrate a file completely.
- Do not touch generated files (`*.g.dart`, l10n output).
