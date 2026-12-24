# ARC-14: Assistant cancel and pass refresh leftovers

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
Two leftovers of the 2026-12-24 cubit review are fixed. Both were found by
reading the code; reproduce each with a failing test first.

## Context
- `ReportAssistantCubit.cancel()` cancels `_subscription`, which is never
  assigned, so the stream goes on and late events can still land.
- `MonthlyPassesCubit._refreshLists` skips `sortMonthlyPasses` and the
  `vehicleId` filter that `load` applies, so the list can change order or
  scope after a write.

## Scope
Touch: those two cubits and their tests. Out of scope: UI, Edge Functions.

## Steps
1. Failing test per item.
2. Make cancel stop the stream and drop late events; share the list building
   between `load` and `_refreshLists`.

## Acceptance criteria
- [ ] No state change after `cancel()`.
- [ ] Same order and filter before and after a write.

## Tests to add
One cubit test per item.

## Commands to verify
```bash
flutter analyze
flutter test test/features/report_assistant test/features/monthly_passes
```

## Pitfalls
- Build on the latest state after an `await` (see `SingleFlight`).
