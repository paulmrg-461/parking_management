# UI-17: Document "use Wrap, not Row, for multi-action headers at 360 dp"

Priority P3 | Size S | Depends on: none | Status: todo

## Goal
`docs/ui-kit.md` records the overflow lesson from the vehicle-history audit.

## Context
Vehicle history session headers (a `Row` with date + lot + lost flag + 4
actions + status) and the amount row overflowed at 360 dp; fixed with a title
row, a `Wrap` of tags and a `Wrap` of actions (`vehicle_history/presentation/widgets/history_session_tile.dart`).
`docs/ui-kit.md` "Module conventions" has the form rules but not this one.

## Scope
Touch: `docs/ui-kit.md` only.

## Steps
1. Under "Module conventions" add a bullet "Dense rows": a row with a title,
   several tags and several actions uses `Wrap(spacing: Space.xs, runSpacing:
   Space.xs)` for tags and actions; never a single `Row` of 4+ children; test
   at 360 dp and 1.6x text (point to the history test name:
   `grep -rn "360" test/features/vehicle_history`).
2. Keep it to 3-4 lines.

## Acceptance criteria
- [ ] Bullet present, accurate test reference.

## Tests to add
None.

## Commands to verify
```bash
grep -n "Dense rows" docs/ui-kit.md
```

## Pitfalls
- Docs are English only.
