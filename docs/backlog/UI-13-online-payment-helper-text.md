# UI-13: Helper text for online-payment grace and minimum fields

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
The online-payment grace-minutes and minimum-amount fields explain themselves
and why they are disabled when online payments are off.

## Context
`lib/features/settings/presentation/settings_page.dart` has controllers
`_onlineGrace` (line ~71, saved at ~886 as `onlinePaymentGraceMinutes`, default
15) and `_onlineMin`. The fields have no helper text and, when the toggle is
off, are disabled with no explanation except the switch subtitle.

## Scope
Touch: the section in `settings_page.dart` (or its extracted widget if ARC-10
landed), `lib/l10n/app_es.arb`, `app_en.arb`, tests. Out of scope: validation
rules, SQL.

## Steps
1. Add l10n keys, e.g. `settingsOnlineGraceHelper` ("Minutes a customer has to
   leave after paying online."), `settingsOnlineMinHelper` ("Smallest amount
   accepted online, in the site currency."), `settingsOnlineDisabledHint`
   ("Turn on online payments to edit this."). Spanish in `app_es.arb`
   (template), English in `app_en.arb`; then `flutter gen-l10n`.
2. Set `InputDecoration.helperText` on both fields; when disabled show the
   disabled hint instead (`helperText` swap).
3. Test: helper visible; disabled hint when the toggle is off; 360 dp + 1.6x
   text test still scrolls without overflow.

## Acceptance criteria
- [ ] Both fields show helper text in es and en.
- [ ] Settings page tests green, including the 360 dp test.

## Tests to add
Two assertions in `settings_page_test.dart`.

## Commands to verify
```bash
flutter gen-l10n
flutter analyze
flutter test test/features/settings
```

## Pitfalls
- Check the real meaning of the grace field in `docs/` (search "grace") before
  writing the sentence; do not invent semantics.
- Money amounts in helper text must not be hardcoded.
