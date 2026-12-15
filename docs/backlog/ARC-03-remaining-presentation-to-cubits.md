# ARC-03: Remaining presentation files without repositories or serviceLocator

Priority P2 | Size L (do one feature per commit) | Depends on: ARC-01 | Status: todo

## Goal
Finish the layering cleanup for every feature not covered by ARC-01/ARC-02.

## Context
Verified offenders:
- `evidence/presentation/session_evidence_sheet.dart`: `SessionEvidenceRepository`
  + `serviceLocator.isRegistered`; `receipt_evidence_url.dart`:
  `serviceLocator<EvidenceLinkResolver>()`.
- `feedback/presentation/receipt_feedback_url.dart`: `FeedbackLinkResolver`.
- `lpr/presentation/gate_page.dart`: `serviceLocator<ConnectivityService>()`;
  `gate_settings_page.dart`: `serviceLocator` for `CategoriesCubit`,
  `LprSettingsCubit`, `UsersCubit` fallbacks.
- `monthly_passes/presentation/monthly_passes_page.dart`:
  `CustomerMessageRepository`, `IssueFiscalDocument`, `InvoicingRepository`.
- `notifications/presentation/notifications_page.dart`: `WebPushService`.
- `receipt_printing/presentation/receipt_print_sheet.dart`: `ReceiptPrinter`,
  `BluetoothPrinterScanner`.
- `records/presentation/records_page.dart`, `vehicle_history/presentation/vehicle_history_page.dart`,
  `widgets/history_body.dart`: `SessionEvidenceRepository`.
- `vehicle_history/presentation/widgets/history_session_tile.dart`:
  `CustomerMessageRepository`, `InvoicingRepository`.
- `settings/presentation/settings_page.dart`: `SpotRepository` (coordinate with ARC-10).
Verify with `grep -rnE "domain/repositories|serviceLocator" lib/features/*/presentation`.

## Scope
Touch: files above + `application/` of those features + `lib/app/di` + tests.
Out of scope: home/check-in/check-out (ARC-01/02), visuals.

## Steps
1. Pick ONE feature (order: evidence, feedback, vehicle_history, records,
   monthly_passes, notifications, lpr, receipt_printing, settings). One commit
   each.
2. For link resolvers (`receipt_*_url.dart`): wrap in a use case
   (`ResolveEvidenceUrl`) in `application`; the receipt builder in the page
   receives the resolved URL (or a callback) via its cubit.
3. For WhatsApp/fiscal calls in tiles: add a method on the feature cubit
   (`enqueueReceiptWhatsapp`, `issueFiscalDocument`) that returns a typed
   result; the tile calls the cubit and shows the localized message.
4. For `gate_settings_page.dart`: the router builds the cubits and passes
   them via `BlocProvider`; delete the `?? serviceLocator<...>()` fallbacks and
   update tests to provide cubits explicitly.
5. Write the cubit test first (success, failure, permission), then refactor
   the widget, then fix widget tests.
6. After the last feature, run the grep from Context. Remaining hits must be
   only in `lib/app/router` or `lib/app/di`.

## Acceptance criteria
- [ ] The grep returns hits only in `lib/app/`.
- [ ] All existing tests pass; each new cubit method has success + failure tests.
- [ ] Offline behavior unchanged: WhatsApp/fiscal calls still show the existing
      offline message.

## Tests to add
Cubit tests under `test/features/<feature>/application/`.

## Commands to verify
```bash
flutter analyze
flutter test test/features
```

## Pitfalls
- `ReceiptPrinter` and `BluetoothPrinterScanner` are platform ports; keep the
  fake in tests (no real Bluetooth).
- Do not change user-facing strings.
- Commit per feature so a failure is easy to isolate.
