# ARC-02: Check-in, check-out and loyalty presentation without repositories or serviceLocator

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
Remove direct domain-repository imports and `serviceLocator` lookups from the
check-in, check-out, desk options, plate memory and loyalty presentation.

## Context
Verified offenders (re-run the greps in Steps):
- `lib/features/check_in/presentation/check_in_page.dart`: imports
  `ReservationRepository`, `VehicleRepository`; asks
  `serviceLocator.isRegistered<LoyaltyStatusCubit>()` (twice).
- `check_in/presentation/widgets/plate_memory.dart`: `VehicleRepository` and
  `serviceLocator<KeyValueStore>()` (reads/writes the remembered plate).
- `check_out/presentation/check_out_page.dart`: `InvoicingRepository`,
  `SessionEvidenceRepository`, `serviceLocator<AttachExitEvidence>()`,
  `<IssueFiscalDocument>()`, `<KeyValueStore>()`, `<LoyaltyStatusCubit>`.
- `check_out/presentation/desk_options.dart`: `LoyaltyRepository`,
  `MerchantRepository` via serviceLocator.
- `check_out/presentation/widgets/sessions_list.dart`, `session_tile.dart`:
  `SessionEvidenceRepository`.
- `loyalty/presentation/desk_loyalty_section.dart`: `LoyaltyRepository`.
`check_out_page.dart` is the subject of ARC-04 (flow cubit); in THIS task only
do the mechanical replacement of lookups with injected cubits/use cases and do
not redesign the page.

## Scope
Touch: the files above, matching cubits/use cases in
`lib/features/{check_in,check_out,loyalty,merchants,vehicles,evidence,invoicing}/application`,
`lib/app/di`, tests.
Out of scope: ARC-04 (orchestration move), UI/visual changes, home (ARC-01).

## Steps
1. `grep -rnE "domain/repositories|serviceLocator" lib/features/{check_in,check_out,loyalty}/presentation`
   and write the list of calls in your notes.
2. `PlateMemory` (KeyValueStore): create `PlateMemoryService` (or a method on
   `CheckInCubit`) in `check_in/application`, backed by `KeyValueStore`. Test
   first: remembers last plate, returns null when empty, tolerates store
   failure.
3. Optional dependencies (`isRegistered<X>`): replace with a constructor
   parameter that is nullable and provided by the route builder in
   `lib/app/router` (the router may use `serviceLocator`; widgets may not).
4. `desk_options.dart`: wrap loyalty/merchant calls in use cases
   (`LoadLoyaltyOptions`, `LoadMerchants` or similar); widgets receive the
   result through the cubit state.
5. `sessions_list.dart`/`session_tile.dart`: take a callback or cubit from
   the parent instead of `SessionEvidenceRepository`.
6. Update tests in `test/features/check_in`, `test/features/check_out`,
   `test/features/loyalty` to provide fakes.
7. Re-run the grep from step 1: only `lib/app/router` may still use the locator.

## Acceptance criteria
- [ ] The grep from step 1 returns no hit in those three presentation folders.
- [ ] Check-in and check-out behave identically (existing tests green).
- [ ] New services/use cases have success and failure tests.

## Tests to add
One unit test per new service/use case; one widget test proving the page
works with a fake injected cubit.

## Commands to verify
```bash
flutter analyze
flutter test test/features/check_in test/features/check_out test/features/loyalty test/features/merchants
```

## Pitfalls
- Idempotency: the `client_ref` is generated BEFORE the first attempt and
  reused on retry/outbox (AGENTS.md section 5). Do not regenerate it inside a
  catch while moving code.
- `check_out_page.dart` is ~636 lines; keep the diff mechanical.
