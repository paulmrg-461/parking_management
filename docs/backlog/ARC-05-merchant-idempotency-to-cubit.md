# ARC-05: Merchant idempotency slot belongs to the cubit, not the repository

Priority P2 | Size M | Depends on: ARC-04 | Status: todo

## Goal
`MerchantRepositoryImpl` becomes stateless; the per-attempt idempotency key for
desk merchant validations lives in the check-out flow cubit.

## Context
`lib/features/merchants/infrastructure/merchant_repository_impl.dart` lines
~39-66 keep `_pendingValidation` (merchant+session attempt id and key) in a
singleton, so two sessions or a retry after logout can reuse a stale key. The
idempotency key must be generated before the first attempt and survive retries
of the SAME attempt only (AGENTS.md section 5).

## Scope
Touch: `merchant_repository_impl.dart`, the `MerchantRepository` port in
`merchants/domain/repositories`, `check_out_flow_cubit.dart` (from ARC-04),
tests. Out of scope: SQL (`add_merchant_validation` already takes
`p_idempotency_key`).

## Steps
1. Test first: cubit keeps ONE key for repeated `applyMerchant(merchant,
   session)` attempts of the same pair, and a NEW key after success or when the
   pair changes.
2. Change the port: `addValidation(..., {required String idempotencyKey})`.
3. Remove `_pendingValidation` and its helper from the impl; pass the key
   through to the RPC.
4. In the cubit, hold `({String attempt, String key})? _pending`; reset on
   success/cancel.
5. Update fakes/mocks in tests; update the impl test.

## Acceptance criteria
- [ ] `grep -n "_pendingValidation" lib` has no hit.
- [ ] The repository impl has no mutable field.
- [ ] Retry of the same pair reuses the key; different pair uses a new key.

## Tests to add
Cubit tests (step 1) and an impl test that the key reaches the RPC params.

## Commands to verify
```bash
flutter analyze
flutter test test/features/merchants test/features/check_out
```

## Pitfalls
- Never generate the key inside a `catch`.
- If ARC-04 is not merged, stop: this task depends on it.
