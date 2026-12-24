# Backlog: pending improvement tasks

Each file `<ID>-<slug>.md` in this folder is ONE self-contained task. You
(a smaller model driven by OpenCode) can do any task alone: open the file,
follow Steps in order, check Acceptance criteria, run Commands to verify.
Do not start a task whose status is not `todo`. Do not mix two tasks.

Verified against the code on 2026-12-09 (branch `feature/supabase`). Line
numbers are hints: if a hint does not match, `grep` for the symbol named next
to it and trust the grep.

## Golden rules (read every time)

1. Read `AGENTS.md` and `docs/agent-memory.md` first (rules, invariants).
2. NEVER run `git checkout`, `git restore`, `git stash` or `git reset`. If you
   broke a file, fix it by editing; if lost, ask the human. Never revert files
   you did not touch: other agents work in the same tree.
3. NEVER run `dart fix --apply` (it already broke imports once). NEVER run
   `dart format .` or any repo-wide formatter: format only the files you edit
   (`dart format <file> ...`).
4. NEVER run `build_runner` without `--build-filter` for the exact file
   (`dart run build_runner build --build-filter="lib/path/file.g.dart"`).
5. One task = one branch (`git switch -c backlog/<ID>-<slug>` from the
   current branch) = one or a few small commits. Do not touch files outside
   the task's Scope.
6. Tests first (red, then green). Write the failing test, see it fail, then
   implement. Never skip, delete or weaken a test to get green.
7. Strings: never hardcode UI text. Edit `lib/l10n/app_es.arb` AND
   `lib/l10n/app_en.arb`, then run `flutter gen-l10n`.
8. Money is integer minor units, formatted only through `Money`
   (`lib/core/money/money.dart`). Colors/sizes come from `Theme.of(context)`
   and `lib/core/theme/tokens.dart` (`Space`, `Radii`, `Layout`).
9. Another agent owns country/currency work (migrations `0161`+, settings,
   `Money`). Do not edit `lib/core/money/*` unless your task says so, and
   re-read it before you start: it may have changed.
10. Do NOT commit unless the human asked you to. When asked: Conventional
    Commits (`feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`,
    scope in parentheses, lower case, imperative, e.g.
    `refactor(home): route slot board reads through SlotBoardCubit`). Run
    `git log --oneline -8` to copy the style. Never push unless asked.
11. When a task lands, update `CHANGELOG.md` (one bullet under Unreleased)
    and, if you changed behavior or invariants, `docs/agent-memory.md`
    (a few lines), then set the task status to `done` in the table below.
12. If a step is unclear or the code disagrees with the task, STOP and write
    the disagreement in your answer. Do not guess.

## Commands (exact)

Flutter (repo root):

```bash
flutter pub get
flutter analyze                         # 0 errors, 0 warnings; SDK deprecation infos are allowed
flutter test test/features/home         # one folder
flutter test test/path/to_test.dart     # one file
flutter test --coverage                 # whole suite (slow)
dart run tool/check_coverage.dart       # coverage ratchet, run after --coverage
flutter gen-l10n                        # after editing .arb files
```

Place a new test under `test/` mirroring the `lib/` path
(`lib/features/home/application/x.dart` -> `test/features/home/application/x_test.dart`).
Use `mocktail` for fakes and `bloc_test` for cubits. Cubits extend
`ResilientCubit`. Each test group covers success, failure and a
security/permission case when the feature has one.

SQL suite (needs Docker; always a NEW throwaway container, never a container
named `supabase-*`, never the dev stack):

```bash
sh docs/backlog/run-sql-suite.sh
```

What the script does, in case you must do it by hand: starts
`docker run -d --name pm-sqltest-X -e POSTGRES_DB=parking -e POSTGRES_USER=supabase_admin -e POSTGRES_PASSWORD=x -v "$PWD/supabase":/sb:ro supabase/postgres:17.6.1.136`,
waits for 4 consecutive successful `psql -U supabase_admin -d parking -Atc 'select 1'`
(the image restarts during init), then runs
`docker exec pm-sqltest-X sh -c 'cd /sb && PGUSER=supabase_admin PGDATABASE=parking sh tests/run.sh'`
and removes the container. The suite is single-use per database. Success ends
with `SQL tests passed`.

Edge Functions (Deno):

```bash
deno test --allow-env --allow-read supabase/volumes/functions
deno check supabase/volumes/functions/<name>/index.ts
```

LPR edge (Python):

```bash
cd edge/lpr && python -m pytest -q
```

Device core (C++ on the host, needs `libssl-dev` and `pip install platformio`):

```bash
cd edge/common/device_core && pio test -e native
```

## Migration rules (any task that touches `supabase/`)

1. Next free number = (highest file in `supabase/migrations/`) + 1. Check with
   `ls supabase/migrations | tail -3` immediately before creating the file:
   the currency agent adds `0161`+ in parallel, so re-check before commit and
   renumber your file if it collides. File name `NNNN_short_name.sql`.
2. Never edit an applied migration. Add a new one.
3. When you redefine a function, copy the LATEST body: find it with
   `grep -ln "function public.<name>" supabase/migrations/*.sql | tail -1`,
   copy that definition, then change only what the task says. Keep
   `security definer` + `set search_path = public` on definers.
4. Since `0149`, default privileges are closed: every new or recreated
   function needs an explicit `revoke all ... from public, anon;` and
   `grant execute ... to authenticated` (or `service_role` for jobs).
5. A function that anon may call must be added to the anon allowlist test in
   `supabase/tests/rpc_test.sql` (search `anon` / `allowlist` in that file).
   Do not grant anon unless the task says so.
6. Append SQL tests to `supabase/tests/rpc_test.sql` BEFORE the final
   `rollback;`. The file must end with `rollback;` and NO trailing newline
   (use `printf`, not `echo`, when appending by script).
7. Every table keeps `lot_id`; RLS reads `current_lot_id()` (header
   `x-lot-id`). Storage and Realtime use membership checks instead.
8. Update `docs/database.md` (RPC catalog / tables) in the same change.

## Priority table

P1 = security/data risk or blocks other work. P2 = quality/UX debt that
users or maintainers feel. P3 = polish, long-term, or needs a decision.
Size: S = under 1 hour, M = a few hours, L = more than a day (split first).
Status: `todo`, `blocked: <reason>`, `done`.

### P1

| ID | Title | Area | Size | Depends on | Status |
|---|---|---|---|---|---|
| [SEC-01](SEC-01-encrypt-hive-boxes.md) | Encrypt sensitive Hive boxes | security | L | none | done |
| [SEC-02](SEC-02-vehicle-global-fields-lot-admin.md) | Lot admins must not edit global vehicle fields | security/sql | M | none | done |
| [SEC-03](SEC-03-default-lot-member-race.md) | Close the default-lot-member trigger window | security/sql | S | none | done |
| [SEC-04](SEC-04-branding-bucket-lot-header.md) | Branding bucket policy vs `x-lot-id` | security/sql | S | none | done |
| [SEC-11](SEC-11-open-shift-idempotency.md) | `open_shift` idempotency key | sql/flutter | M | none | done |
| [SEC-12](SEC-12-pass-payment-inprogress-guard.md) | Pass payment in-progress guard on every path | sql/flutter | M | none | done |
| [OPS-08](OPS-08-deno-check-push-dispatch.md) | Fix `deno check` type error in push-dispatch | edge fn | S | none | done |
| [OPS-06](OPS-06-coverage-ratchet.md) | Run and fix the coverage ratchet | ci | M | none | done |
| [OPS-10](OPS-10-release-apk-plugin-registrant.md) | Release APK fails with stale GeneratedPluginRegistrant | build | S | none | done |

### P2

| ID | Title | Area | Size | Depends on | Status |
|---|---|---|---|---|---|
| [ARC-01](ARC-01-home-presentation-to-cubits.md) | Home: no domain repositories/serviceLocator in presentation | flutter | M | none | done |
| [ARC-02](ARC-02-checkin-checkout-presentation-to-cubits.md) | Check-in/out/loyalty: same, part 2 | flutter | M | none | done |
| [ARC-03](ARC-03-remaining-presentation-to-cubits.md) | Remaining presentation files: same, part 3 | flutter | L | ARC-01 | done |
| [ARC-04](ARC-04-check-out-flow-cubit.md) | `CheckOutFlowCubit` | flutter | L | ARC-02 | done |
| [ARC-05](ARC-05-merchant-idempotency-to-cubit.md) | Move merchant idempotency slot into the cubit | flutter | M | ARC-04 | done |
| [ARC-06](ARC-06-extra-lints.md) | Enable `discarded_futures`, `cancel_subscriptions`, `close_sinks` | lint | M | none | done |
| [ARC-07](ARC-07-layer-rules-test.md) | Layer-rule test (no infra imports / serviceLocator in UI) | test | M | ARC-01..03 | done |
| [ARC-14](ARC-14-assistant-cancel-and-pass-refresh.md) | Assistant `cancel()` is a no-op; pass refresh loses order and filter | flutter | S | none | done |
| [ARC-10](ARC-10-settings-page-split.md) | Split `settings_page.dart` | flutter | L | none | todo |
| [ARC-11](ARC-11-long-build-methods.md) | Shorten the 5 long build methods in home | flutter | M | none | done |
| [ARC-13](ARC-13-check-in-form-controller.md) | `CheckInFormController` | flutter | M | none | todo |
| [UI-01](UI-01-money-text-uses-money.md) | `MoneyText` -> `Money.format` | ui-kit | S | none | done (country/currency change) |
| [UI-02](UI-02-search-field-icon-buttons.md) | SearchField buttons -> `AppIconButton` | ui-kit | S | none | done |
| [UI-03](UI-03-desktop-autofocus-enter-contract.md) | `isDesktopLike` to core + Enter/autofocus contract | ui-kit | M | UI-02 | done |
| [UI-04](UI-04-shared-plate-gate.md) | Shared `PlateGate` card | ui-kit | M | none | done |
| [UI-05](UI-05-shared-error-banner.md) | Shared live-region `ErrorBanner` | ui-kit | S | none | done |
| [UI-06](UI-06-copyable-code-widget.md) | `CopyableCode` widget | ui-kit | S | none | done |
| [UI-07](UI-07-compact-error-state.md) | Compact inline `ErrorState` | ui-kit | S | none | done |
| [UI-09](UI-09-layout-tokens.md) | Layout tokens (side panel, primary action, chart, icons) | ui-kit | M | none | done |
| [UI-11](UI-11-exit-photos-photo-strip.md) | Exit-photo chips -> `PhotoStrip` | ui | S | none | done |
| [UI-13](UI-13-online-payment-helper-text.md) | Helper text for online-payment grace/min fields | settings | S | none | done |
| [UI-14](UI-14-settings-dirty-indicator.md) | Reactive "unsaved changes" in settings save bar | settings | M | ARC-10 | done |
| [SEC-05](SEC-05-platform-admin-error-code.md) | Specific "platform admin required" error | sql/flutter | M | none | done |
| [SEC-08](SEC-08-public-evidence-phase.md) | `phase` in public evidence RPC + grouping | sql/edge/flutter | M | none | done |
| [SEC-13](SEC-13-idempotency-payload-hash.md) | Reject idempotency-key reuse with a changed payload | sql | L | none | done |
| [SEC-15](SEC-15-assistant-expired-token.md) | Assistant reports an expired session as an AI error | edge fn | S | none | todo |
| [SEC-14](SEC-14-pbkdf2-web-inline.md) | PBKDF2 PIN hashing blocks the web UI thread | flutter | M | none | done |
| [I18N-01](I18N-01-whatsapp-dial-code.md) | WhatsApp reservation/waitlist/reminder numbers lack the country dial code | sql | M | none | done |
| [I18N-02](I18N-02-currency-dependent-thresholds.md) | Reset currency-dependent thresholds (`anomaly_settings.shortage_min_amount`) on currency change | sql | S | none | done |
| [I18N-03](I18N-03-business-timezone-editor.md) | Edit `business_timezone` from the settings page | flutter | M | none | done |
| [OPS-01](OPS-01-parametrize-compose-container-names.md) | Compose container names block a second stack | ops | M | none | done |
| [OPS-07](OPS-07-pin-platformio.md) | Pin PlatformIO in CI | ci | S | none | done |
| [OPS-12](OPS-12-compact-agent-memory-changelog.md) | Compact `agent-memory.md` and `CHANGELOG.md` | docs | M | none | done |
| [EDG-06](EDG-06-barrier-open-idempotency.md) | Idempotency key for manual barrier openings | sql/flutter | M | none | done |
| [EDG-02](EDG-02-heartbeat-detector-latency.md) | Real `detector_ms_p95` in LPR heartbeat | edge | S | none | done |
| [EDG-03](EDG-03-retry-after-http-date.md) | Parse `Retry-After` HTTP-date | edge | S | none | done |

### P3

| ID | Title | Area | Size | Depends on | Status |
|---|---|---|---|---|---|
| [ARC-08](ARC-08-money-injection.md) | Remove the mutable `Money` singleton | flutter | L | none (country/currency merged: `0161`/`0162`, `lib/core/region/`) | todo (re-read `money.dart` first) |
| [ARC-09](ARC-09-material-ui-migration.md) | Migrate `flutter/material.dart` to `material_ui` | flutter | L | SDK check | blocked: package not a dependency; needs spike |
| [ARC-12](ARC-12-flutter-stable-channel.md) | Move from Flutter beta to stable | build | M | SDK constraint | blocked: waits for stable to reach the SDK constraint |
| [ARC-15](ARC-15-pass-cache-vehicle-filter.md) | Pass cache ignores the vehicle filter | flutter | S | none | todo |
| [UI-08](UI-08-shared-kpi-header.md) | `KpiHeader` to `core/widgets` | ui-kit | S | none | done |
| [UI-10](UI-10-spot-cell-long-stay-flag.md) | `SpotCellView` long-stay flag | ui | S | none | done |
| [UI-12](UI-12-payment-sheet-sticky-cta.md) | Payment dialog as bottom sheet with sticky "Cobrar" | ui | L | design | done |
| [UI-15](UI-15-shift-history-empty-cta.md) | CTA on shift-history empty state | ui | S | none | done |
| [UI-16](UI-16-remaining-literal-sizes.md) | Last literal sizes (7/28/64, SectionHeader 2/32) | ui-kit | S | UI-09 | done |
| [UI-17](UI-17-ui-kit-wrap-pattern-doc.md) | Document "Wrap not Row" pattern | docs | S | none | done |
| [UI-18](UI-18-slot-group-header-libres.md) | Slot group header "N libres" | ui | S | none | done |
| [UI-19](UI-19-portuguese-translation.md) | Portuguese (pt-BR) translation | l10n | L | none | todo (future) |
| [UI-20](UI-20-sidebar-footer-scroll.md) | Sidebar footer scrolls on short windows | ui | S | none | done |
| [SEC-06](SEC-06-allowed-origins-public-checkout.md) | `ALLOWED_ORIGINS` for payment/renewal intents | edge fn | S | none | done |
| [SEC-07](SEC-07-remove-legacy-evidence-path.md) | Remove legacy evidence/feedback id+plate path | sql/edge/flutter | M | retention window | blocked: wait for retention window to expire |
| [SEC-09](SEC-09-public-tariff-estimate.md) | Booking price estimate from a public tariff RPC | sql/flutter | M | none | done |
| [SEC-10](SEC-10-server-withdrawal-limit.md) | Server rule: withdrawal <= expected cash | sql | S | none | blocked: needs user decision |
| [OPS-02](OPS-02-smoke-gotrue-lockout-hook.md) | Real smoke: GoTrue lockout hook | ops | S | stack | todo (manual) |
| [OPS-03](OPS-03-smoke-lpr-rtsp-systemd.md) | Real smoke: LPR `--config` with RTSP camera + systemd | ops | M | hardware | todo (manual) |
| [OPS-04](OPS-04-smoke-wompi-sandbox.md) | Real smoke: Wompi sandbox events, lookups and retries | ops | S | Wompi sandbox keys | todo (manual) |
| [OPS-05](OPS-05-smoke-envoy-xff-hops.md) | Real smoke: `ENVOY_XFF_TRUSTED_HOPS` behind a proxy | ops | S | proxy | todo (manual) |
| [OPS-09](OPS-09-deno-fmt-decision.md) | Decide and apply Deno formatting style | edge fn | S | none | blocked: needs user decision |
| [OPS-11](OPS-11-kotlin-agp-warnings.md) | Kotlin / AGP / firebase_core build warnings | build | M | none | todo |
| [EDG-01](EDG-01-lpr-onnx-detector-adapter.md) | ONNX/TensorRT plate detector adapter | edge | L | none | done |
| [EDG-04a](EDG-04a-barrier-ed25519-port.md) | Barrier firmware: Ed25519 port (mbedTLS/libsodium) | firmware | L | none | todo |
| [EDG-04b](EDG-04b-barrier-json-parser.md) | Barrier firmware: command JSON parser | firmware | M | none | todo |
| [EDG-04c](EDG-04c-barrier-ota-signed-rollback.md) | Barrier firmware: signed OTA + rollback | firmware | L | EDG-04a | todo |
| [EDG-04d](EDG-04d-barrier-persisted-nonce-highwater.md) | Barrier firmware: persisted `cmd_hw` | firmware | M | none | todo |
| [EDG-05](EDG-05-same-second-command-reissue.md) | Server re-issue for same-second command collision | sql/edge | M | none | done |

## Task file layout

Every task file has: Goal, Context, Scope (Touch / Out of scope), Steps,
Acceptance criteria, Tests to add, Commands to verify, Pitfalls.
