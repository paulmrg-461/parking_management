# ARC-15: Pass cache ignores the vehicle filter

Priority P3 | Size S | Depends on: none | Status: done

## Goal
A filtered pass read neither shrinks the offline cache nor loses its filter
offline.

## Context
In `MonthlyPassRepositoryImpl.list({vehicleId})`
(`lib/features/monthly_passes/infrastructure/`), found by reading the code:
- Online, the filtered rows go to `cacheAll`, which deletes every cached pass
  of the active lot first: the offline list keeps only that vehicle.
- Offline (`NetworkFailure`), `readAll()` returns every pass of the lot,
  whatever `vehicleId` was asked.

No screen passes `vehicleId` today, so nobody sees it yet.

## Scope
Touch: that repository and its test. Out of scope: UI, the Hive box format.

## Steps
1. Failing test for each point.
2. Call `cacheAll` only for an unfiltered read; filter `readAll()` by
   `vehicleId`.

## Acceptance criteria
- [x] A filtered online read leaves the cache as it was.
- [x] A filtered offline read returns only that vehicle's passes.

## Tests to add
Two in `monthly_pass_repository_impl_test.dart`.

## Commands to verify
```bash
flutter analyze
flutter test test/features/monthly_passes
```

## Pitfalls
- An unfiltered read must still replace the whole lot, so deleted passes go.
