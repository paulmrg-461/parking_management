# UI-01: `MoneyText` must format through `Money`

Priority P2 | Size S | Depends on: none | Status: done (MoneyText now calls Money.format since the country/currency change)

## Goal
`MoneyText` shows amounts in the site currency (`Money.format`) instead of the
hard-coded COP `Formatters.money`.

## Context
`lib/core/widgets/money_text.dart` (verified 2026-12-09) calls
`Formatters.money(amount)` ("A COP amount formatted for es_CO") while dialogs
call `Money.format` (site currency). With a USD site, `MoneyText` would still
print COP. The currency agent may already have changed this: check first.

## Scope
Touch: `lib/core/widgets/money_text.dart`, its test, any raw
`Text(Money.format(x))` in dialogs that should use `MoneyText`
(`grep -rn "Text(Money.format" lib`). Out of scope: `lib/core/money/*`,
`Formatters`.

## Steps
1. `cat lib/core/widgets/money_text.dart`. If it already calls `Money.format`
   or an injected formatter, set status to `done` and STOP.
2. Test first: with `Money.configure(Currency.usd)` (or the current equivalent
   API; read `money.dart`) `MoneyText(5000)` shows the USD string; with COP it
   shows `$5.000`.
3. Replace `Formatters.money(amount)` with `Money.format(amount)`; keep the
   tabular-figures style.
4. Replace raw `Text(Money.format(..))` in the check-out dialogs with
   `MoneyText` only where the style matches (tabular figures wanted).
5. Update doc line in `docs/ui-kit.md` ("MoneyText ... site currency").

## Acceptance criteria
- [ ] `grep -n "Formatters" lib/core/widgets/money_text.dart` has no hit.
- [ ] Tests pass for COP and USD.

## Tests to add
`test/core/widgets/money_text_test.dart` (COP + second currency).

## Commands to verify
```bash
flutter analyze
flutter test test/core/widgets
```

## Pitfalls
- Reset the ambient currency in `tearDown` (it is global state in tests).
- Amounts are integer minor units; never divide by 100 in the widget.
