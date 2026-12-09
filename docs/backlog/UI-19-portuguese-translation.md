# UI-19: Portuguese (pt-BR) UI translation (future)

Priority P3 | Size L | Depends on: the country/currency work (it may add pt-BR currency/locale handling) | Status: todo (future; ask the human before starting)

## Goal
The app can run in Brazilian Portuguese.

## Context
Localization: `l10n.yaml` at the root, ARB sources `lib/l10n/app_es.arb`
(template) and `app_en.arb`, generated with `flutter gen-l10n`. The arb files
are large (4000+ lines). Country/currency settings are owned by another agent;
this task is strings only.

## Scope
Touch: new `lib/l10n/app_pt.arb` (or `app_pt_BR.arb`; check how
`l10n.yaml` and supported locales are declared), language picker
(`lib/core/widgets/language_button.dart`), supported locales list, tests.
Out of scope: currency, tax rules, server-sent texts (WhatsApp templates,
notifications).

## Steps
1. Read `l10n.yaml`, `language_button.dart` and where `supportedLocales` is set
   (`grep -rn supportedLocales lib`).
2. Create the ARB with every key from `app_es.arb` (script it: load es JSON,
   write the same keys; copy `@key` metadata/placeholders exactly; translate
   values). Translate in batches of ~300 keys; keep ICU placeholders
   (`{count}`, plurals) intact.
3. Run `flutter gen-l10n`; fix missing-key warnings (`untranslated-messages-file`
   if configured).
4. Add the locale to the picker and `supportedLocales`.
5. Add a test that every key in `app_es.arb` exists in `app_pt.arb` (parse the
   JSON, compare key sets) and placeholders match.
6. Run the app in pt and check long strings at 360 dp (Portuguese is longer).

## Acceptance criteria
- [ ] Key parity test passes; `flutter gen-l10n` clean.
- [ ] Language picker offers pt; selection persists like es/en.
- [ ] Existing es/en tests still pass.

## Tests to add
`test/l10n/arb_parity_test.dart` (es vs pt, es vs en).

## Commands to verify
```bash
flutter gen-l10n
flutter analyze
flutter test test/l10n test/core
```

## Pitfalls
- Never machine-translate placeholders or plural syntax.
- Do not edit generated `app_localizations*.dart` by hand.
