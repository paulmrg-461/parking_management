# UI-09: Layout tokens (side panel, primary action, chart heights, icon scale)

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
Literal sizes in feature code come from `Layout` in `lib/core/theme/tokens.dart`.

## Context
`Layout` today: `maxContent 1080`, `maxForm 560`, `railBreakpoint 900`,
`homeSplit 1000`, `sidebar 264`, `sidebarCollapsed 84`, `minTouch 48`,
`thumbnail 96`, `iconTile 40`, `iconTileSm 32`, `navIcon 20`, `maxDialog 520`.
Missing (from the UX audits): home side panel width 336 dp, primary action
height 52 dp, chart heights (trend/forecast cards), icon size scale
(small/medium/large).

## Scope
Touch: `tokens.dart` (additive), home widgets with those literals, check-in
submit bar, tests. Out of scope: renaming existing tokens, UI-16.

## Steps
1. Find the literals: `grep -rnE "\b(336|52)\b" lib/features/home lib/features/check_in lib/features/check_out | grep -v l10n`
   and chart heights `grep -rn "height:" lib/features/home/presentation/widgets/{trend_card,forecast_card}.dart`
   (if file names differ, `ls` the folder).
2. Add tokens: `sidePanel = 336.0`, `primaryAction = 52.0`, `chartHeight`,
   `chartHeightSm` (use the values already in code), and `IconSize`
   (`sm 16`, `md 20`, `lg 24`) only if at least 3 call sites use them.
3. Replace literals; behavior and pixels must not change.
4. Document the new tokens in `docs/ui-kit.md` Tokens section.

## Acceptance criteria
- [ ] The literals found in step 1 are gone from feature code.
- [ ] Goldens/widget tests unchanged and green.

## Tests to add
A token test is not needed; rely on existing layout tests (360 dp tests).

## Commands to verify
```bash
flutter analyze
flutter test test/features/home test/features/check_in
```

## Pitfalls
- Same numeric value does not always mean the same meaning: name tokens by
  role, not by number.
