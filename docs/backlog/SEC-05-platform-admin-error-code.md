# SEC-05: Specific error for "platform admin required"

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
A lot admin who calls a platform-only RPC sees "platform administrator
required", not the generic "admin required".

## Context
`require_platform_admin()` (`0153_platform_admin.sql:152-166`) and
`update_vehicle_flags` (`0158`/`0159`) raise `AdminRequiredError`, the same
code used for lot-admin checks (`0126_ai_usage.sql`). The Flutter mapper lists
it in `lib/core/network/supabase_error_mapper.dart` (line ~12) and
`lib/core/l10n/failure_messages.dart:39` maps `AdminRequiredError` to
`errorForbidden`.

## Scope
Touch: new migration redefining `require_platform_admin` and the functions that
raise it for platform checks only (grep `require_platform_admin` and
`AdminRequiredError` in the latest definitions), error mapper,
`failure_messages.dart`, l10n, SQL + Dart tests.
Out of scope: lot-admin checks (keep `AdminRequiredError`).

## Steps
1. Test first: SQL: lot admin calling a platform RPC gets
   `PlatformAdminRequiredError`; operator still gets the old code where
   applicable. Dart: mapper turns the code into a typed failure with its own
   l10n message.
2. Migration: `create or replace` `require_platform_admin()` copying the
   latest body, change the exception text. For `update_vehicle_flags` copy its
   latest body (0159) and change only the platform check message.
3. Keep grants (re-issue them: 0149 rule).
4. Add `PlatformAdminRequiredError` to the mapper list and
   `failure_messages.dart` -> new key `errorPlatformAdminRequired`
   (es + en arb, `flutter gen-l10n`).
5. grep callers that match on the old code for platform RPCs
   (`grep -rn "AdminRequiredError" lib test supabase`) and update them.

## Acceptance criteria
- [ ] New code appears only for platform-only checks.
- [ ] Message shown in UI is specific in es and en.
- [ ] SQL suite + Dart tests green.

## Tests to add
SQL + mapper + failure message tests.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
flutter gen-l10n
flutter analyze
flutter test test/core
```

## Pitfalls
- Existing SQL tests may assert `AdminRequiredError` for platform RPCs: update
  those assertions (do not delete them).
