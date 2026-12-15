# UI-16: Remaining literal sizes

Priority P3 | Size S | Depends on: UI-09 | Status: todo

## Goal
Replace the last literal sizes in the shell and `SectionHeader` with tokens.

## Context (verified)
- `lib/app/shell/sidebar/sidebar_header.dart` lines ~46-47: `width: 7, height: 7`
  (the dot for "current page in a closed section").
- `lib/app/shell/sidebar/sidebar_footer.dart` lines ~182-183: `width: 28,
  height: 28`.
- `lib/features/settings/presentation/widgets/settings_branding_cards.dart`
  lines ~34-35: `64 x 64` (logo preview).
- `lib/core/widgets/section_header.dart`: icon chip `32 x 32` (line ~36),
  icon `size: 18`, and the literal `2` spacing nearby (check with
  `grep -n "[^0-9.]2[,)]" lib/core/widgets/section_header.dart`).

## Scope
Touch: those files and `tokens.dart` (additive).

## Steps
1. Reuse `Layout.iconTileSm` (32) in `SectionHeader`; use `Space.xxs` (2.0)
   for the 2 literal.
2. Add tokens by role: `Layout.statusDot = 7` (add a
   named const with a comment), `Layout.avatar = 28`, `Layout.logoPreview = 64`.
3. Replace usages; no pixel change.

## Acceptance criteria
- [ ] The literals listed are gone; widget tests green.

## Tests to add
None (existing tests).

## Commands to verify
```bash
flutter analyze
flutter test test/app test/core test/features/settings
```

## Pitfalls
- Do not round values (7 stays 7) or the golden/layout tests may move.
