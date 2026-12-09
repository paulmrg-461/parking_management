# ARC-08: Remove the mutable `Money` singleton

Priority P3 | Size L | Depends on: the currency/country work being merged | Status: blocked: wait for currency work, then re-read `lib/core/money/money.dart`

## Goal
Currency reaches formatting code through context/cubit instead of the global
`Money.configure(...)`.

## Context
At the time of writing, `lib/core/money/money.dart` holds a static
`_currency` set by `BrandingCubit` (`lib/features/settings/application/branding_cubit.dart`
lines ~86 and ~94 call `Money.configure`). `Money.format` reads the global,
so formatting depends on call order and cannot be tested in parallel. Another
agent is changing money/currency (migrations `0161`+); do not start before it
lands. Describe the target by behavior, not by current names.

## Scope
Touch (after re-reading): `money.dart`, `branding_cubit.dart`, an
`InheritedWidget`/`BuildContext` extension (`context.money`), widgets calling
`Money.format`, PDF/thermal receipt builders (they have no BuildContext: pass a
`MoneyFormatter` value).
Out of scope: changing minor-unit semantics or supported currencies.

## Steps
1. Confirm status with the human; re-read `money.dart` and `grep -rn "Money\." lib | wc -l`.
2. Introduce an immutable `MoneyFormatter(Currency)` with `format/input/parse`
   (copy logic from the current statics; tests first for COP and USD).
3. Provide it with a widget `MoneyScope` high in `ParkingApp`, fed by
   `BrandingCubit` state; add `context.money`.
4. Migrate call sites folder by folder (one commit per feature), keeping a
   deprecated static shim until the last folder is done.
5. For non-widget code (receipts, PDFs, cubits) inject a `MoneyFormatter`.
6. Delete the static shim and `configure`.

## Acceptance criteria
- [ ] `grep -rn "Money.configure\|static Currency" lib` has no hit.
- [ ] COP and USD golden strings unchanged (`$5.000`, `US$50.00` today).
- [ ] All tests pass.

## Tests to add
`MoneyFormatter` unit tests; a widget test that a `MoneyScope` change repaints
amounts.

## Commands to verify
```bash
flutter analyze
flutter test
```

## Pitfalls
- Public pages format with an explicit lot currency (`formatAs`): keep that.
- Never divide by 100 in widgets (AGENTS.md section 5).
