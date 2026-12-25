# Agent memory

Durable context for any agent working on this repo. Read this first, then
`AGENTS.md` (rules) and `PROGRESS.md` (product history). Full 2026 history is
archived in `docs/archive/agent-memory-2026.md`.

Last updated: 2026-12-24.

## Stack and current state

- Flutter (`android`, `web`, `linux`) + self-hosted Supabase only. Never
  reintroduce FastAPI, Alembic, Dio, Redis or `backend/`.
- Schema owner: `supabase/migrations/0001..0204` (applied by
  `supabase-migrate`); SQL RPCs own business logic; RLS everywhere.
- Latest migrations: `0168` WhatsApp dial code trigger, `0169` low-feedback
  alert, `0170` public booking estimate, `0171` business timezone validation,
  `0172` GoTrue metadata second-write fix, `0173` platform-admin error code,
  `0174`-`0176` idempotency keys bound to a payload hash,
  `0177` idempotent manual barrier openings, `0178` category stored on the
  session, `0179` bigint pricing, `0180` entry age and discount limits,
  `0181` payment reconciliation, `0182` fiscal sweeper and LPR time zone,
  `0183` AI usage ledger, `0184` pass vehicle scope, `0185` `search_vehicles`,
  `0186` invoice requests, `0187` uninvoiced pass payments,
  `0188`-`0190` direct writes, vehicle registration and renewals per lot,
  `0191` withdrawal limit, `0192` free exits need an admin,
  `0193` back-dated exit notice, `0194` free exits by validation and
  `stored_write_result`, `0195` account access guards,
  `0196` reservation and waitlist races, `0197` report totals and
  `pricing_delta`, `0198` device alerts, `0200` receipt of a pass payment,
  `0201` push queue and error report limits, `0202` last admin of a lot and
  waitlist turn at check-in, `0203` barrier and LPR guards (one opening per
  event, none for late data), `0204` device log limit and firmware manifest.
  There is no `0199`.
- `supabase/.gitignore` hides every function file it does not name: a new module
  needs its own line. `_shared/imports_test.ts` fails in CI when one is missing.
- Flutter: ~3080 tests green, 2 skipped (`test/integration` needs live env);
  `flutter analyze` 0 errors/warnings (only pinned SDK deprecation infos).
  Deno: `public-evidence` 6, `device-gateway` 59 green; `pytest` edge/lpr green.
- Web release build has been green with:
  `flutter build web --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.
- OpenSpec: all software specs archived; only hardware changes active. Backlog
  statuses live in `docs/backlog/README.md`.

## Invariants

- Roles: client role is the effective role of the active lot
  (`EffectiveRoleCubit`); widgets use `context.watchLotAdmin()` /
  `readLotAdmin()`, never `session.user.role`. `is_admin()` = platform admin
  or admin of the `x-lot-id` lot; `require_platform_admin()` raises
  `PlatformAdminRequiredError`; lot-admin checks raise `AdminRequiredError`.
- RLS/multi-lot: every table carries `lot_id`; policies read
  `current_lot_id()` from `x-lot-id`. Storage/Realtime use membership helpers
  because headers are stripped on those channels.
- `0149`: every new/recreated function needs an explicit grant; functions stay
  `postgres, service_role` only unless explicitly public (allowlist test).
- Direct inserts: `client_lot_id()` (`0188`) fills the lot from `x-lot-id` only
  for the `authenticated` role; definer, cron and seed writers must name it.
  Creates of categories, tariffs, vehicles and passes are never queued offline.
- Queued edits carry the lot in `PendingMutation.lotId` (not in the payload: a
  merge rewrites it and `update_vehicle_details` refuses unknown keys). Capture
  it before the first `await` of the write and pass it to the remote and to the
  local cache. `null` = entry of an older app.
- Vehicle scope = visit, pass, reservation or `registered_lot_id` (`0189`); the
  rule is repeated in `search_vehicles` and `update_vehicle_details`.
- Money: integers in minor units; format only through `Money`/`MoneyText`
  (`core/money`), never divide by 100 or hardcode `$`.
- Idempotency: generate `client_ref` BEFORE the first attempt, reuse on retry
  and in Hive outbox; never generate inside catch. `client_entry_time` /
  `client_exit_time` captured at confirmation, validated against
  `MAX_CLIENT_CLOCK_SKEW`.
- A key reused with another payload raises `IdempotencyKeyReusedError`. The
  check-in/out hash leaves out what an outbox replay may change (client times,
  lot, evidence, category): never add those to it.
- A stay is priced with `parking_sessions.category_id`, never with the
  vehicle's current category.
- Retry keys live in the cubit (`AttemptKeys`), with the lot captured before
  the first request. Never show an error after a committed write: report the
  invoice result apart (`FiscalOutcome`).
- Wompi: only a fresh event that signs the default property list is trusted
  directly; any other signed event is confirmed with the Wompi API first
  (`_shared/wompi_gateway.ts`). Do not widen that window.
- `fiscal_invoice_requests` holds personal data: no API role may read it.
- `search_vehicles` repeats the scope of `vehicle_in_current_lot`; change both
  together (parity test in `vehicle_scope_test.sql`).
- A rule added to an RPC that old apps call raises a message they already
  translate and names the exact rule in the `hint` (`0191`, `0192`,
  `0196`);
  `_byHint` in `supabase_error_mapper.dart` reads it.
- `check_out`: `exempt`, and `monthly_pass` without a valid pass, need an admin
  of the lot. Check after `claim_idempotent` and the settlement, never before.
- `held_charges` (encrypted, per user and lot, 24 h: under the 48 h purge of
  `idempotency_keys`) keeps charges without an answer. Resend one only after the
  server says the stay is closed, never through the outbox; it holds no buyer
  data or photos, and a storage failure never stops a charge.
- "Already inside" / "already processed" may be this device's own lost write: ask
  `stored_write_result` with the held keys, never resend the first request.
- A pass has one charge, and a manual renewal moves the dates of that pass: never
  print its current dates as the period of an old payment
  (`pass_payment_receipt`). Its `paid_at_local` is a wall clock: do not convert it.
- Pass receipts share their rows on screen, PDF and thermal paper:
  `core/receipt/pass_receipt_lines.dart`.
- Large text is audited on the real app (`integration_test/support/
  large_text_tests.dart`); the font of `flutter test` is too wide for it.
- Lock order of a parking group: advisory `group:<lot>:<group>`, then
  `reservation_waitlist` rows, then `category_reservations` rows (`check_in`,
  `waitlist_expire_group`). Jobs isolate the error of each lot or group. The
  check-in trigger on turns (`0202`) runs after the holds: it must never wait for
  a turn (`skip locked`), the job finishes what it skips.
- Push: `take_push_batch` (`0201`) decides what is sent. `device_tokens` and
  `web_push_subscriptions.created_at` mean "since it belongs to this user".
- Access, role or lot of a user change only through `admin_update_user` or
  `set_lot_member` (last-admin rule under a lock), never with plain writes.
- `anon` reads no row of `parking_settings` (its policy depends on
  `parking_lots`). Restrict the columns before repairing that policy.
- PDF builders return a flat `List<pw.Widget>` for `MultiPage`; a `Column`
  around a table or a list cannot break a page and never ends.
- CSV cells go through `core/utils/csv.dart` (formula guard).
- `exit_backdated` and `exit_free_validation` notices grow in place
  (`created_at` moves forward): the
  notifications cubit compares dates, never only ids.
- Offline: cash/shift actions disabled offline and never queued; check-in/out
  outbox entries carry `userKey`.
- WhatsApp queue `to_phone` is international digits without `+` (trigger
  `0168` applies `lot_phone_e164`); reservations/waitlist keep national form.
- `ParkingSettings.businessTimezone == ''` means unknown/old cache; new
  editable settings need a `FieldSpec` in `core/sync/conflict/entity_fields.dart`.
- Layering guard: `test/architecture/layer_rules_test.dart`; presentation has
  no `domain/repositories` imports or `serviceLocator`; `knownViolations` is
  empty.
- UI: Material 3 tokens (`core/theme/tokens.dart`), 48 dp targets, 4 UI states
  (skeleton/success/empty+CTA/error+retry), `context.l10n` only, 8pt grid.
- GoTrue creates users with a second `app_metadata` update (`0172`); account
  bootstrap smoke: `sh supabase/tests/bootstrap_admin.sh`.
- `public_booking_estimate` is anon, returns null without hourly tariff;
  estimate failures never block booking. `public-evidence` returns tolerant
  `phase` (`entry` default).
- Barrier gateway bumps same-second `issued_at` per device and drops bumped
  commands past `expires_at`; firmware high-water mark is strict.

## Commands

```bash
flutter analyze
flutter test
sh docs/backlog/run-sql-suite.sh
deno test --allow-env --allow-read supabase/volumes/functions
cd edge/lpr && python -m pytest -q
sh supabase/tests/e2e.sh          # needs stack at SUPABASE_URL
flutter test -d linux integration_test/app_flow_test.dart
```

- Scripts: `sh supabase/tests/ops_scripts.sh` (backup, restore, healthcheck, preflight,
  generate-env; no Docker) and `sh supabase/tests/migrate_runner.sh`.
- SQL suite runs against a scratch DB inside a disposable Postgres container;
  never `docker compose down` on the dev stack for tests.
- Compose container names honor `CONTAINER_PREFIX` (default `supabase`), ports
  `API_GW_HTTP_PORT` / `STUDIO_PORT` / `POSTGRES_PORT` /
  `POOLER_PROXY_PORT_TRANSACTION`; second stack recipe in `docs/setup-local.md`.
- `dart format` uses repo formatting; do not `dart fix --apply`; code/tests/
  docs/comments in English, commits Conventional Commits, push immediately.

## Known gotchas

- Deploys follow `docs/runbook-deploy.md` (rehearsed `0167` → `0198`). In the
  `supabase/postgres` image every `drop trigger` / `create policy` by `postgres`
  also takes ACCESS EXCLUSIVE on all `auth.*` and `storage.*` tables
  (`supautils`), so a long migration should do it before the slow part or not at
  all.
- Restore into a new database and swap names; never `pg_restore --clean` over a
  newer schema, never `--no-owner`.
- Envoy keeps an address that left DNS while its last health check was good, and
  checks a cluster without traffic only every 60 s: after a container changed its
  address, requests failed for minutes (503; 502 from `device-gateway`). Hence
  `ignore_health_on_host_removal` in `cds.yaml`, and `restore.sh` stops the gateway.
- Storage keeps content type and cache header in `user.supabase.*` attributes of the
  files; `tar` (busybox in the images) drops them. `restore.sh` writes them again
  from `storage.objects.metadata`. `restore.sh` must stay one file.
- A dump loses the image's own grants on the `graphql` schemas and the fixed
  `search_path` of `net.http_get/post`. Nothing here uses them; look there first if
  that changes.

- CORS: `payment-intent`, `pass-renewal-intent`, `admin-users` and
  `report-assistant` answer their own CORS (Envoy route
  `functions-v1-own-cors`). A new global header on the Dart `SupabaseClient`
  must be added to `_shared/cors.ts` or every browser call to them fails.
  Checkout accepts only the origin of `PAYMENT_REDIRECT_BASE_URL` (or
  `PUBLIC_ALLOWED_ORIGINS`). Envoy template changes need
  `docker compose restart api-gw functions`.
- Local storage: use `keepCopy`/`readCopy` (`lib/core/storage/local_copy.dart`) for
  caches; a storage failure must never fail a charge or a list. A new box that can be
  rebuilt from the server goes in `rebuildableBoxes`; any other one is never deleted.
  The locked `hive_ce` is 2.22.0; on the web its `boxExists` keeps a connection that
  blocks deleting the box, so use `emptyStoredBox`.
- Clean up after a replayed mutation in `afterSettled`, not in `replay`: the queue can
  still fail to store the result and send it again.
- `test/core/storage/hive_web_test.dart` only runs in a browser:
  `CHROME_EXECUTABLE=/usr/bin/chromium flutter test --no-pub --platform chrome <file>`.
  The `flutter` job of CI runs it.
- Workflows without Xvfb: `dbus-run-session mutter --headless --virtual-monitor
  1280x800 -- flutter test -d linux integration_test/parking_workflow_test.dart`.
- Cubit writes: use `SingleFlight` (`lib/core/state/single_flight.dart`), not a
  guard read from the state (a refresh replaces it). After an `await` build on
  `latestOr(captured)`, emit success before the refresh, and keep the refresh
  best effort behind a request token. Reproduce races with
  `test/helpers/gate.dart` in `*_race_test.dart`.
- `edge/lpr` supports `onnx` detector when `models.detector.engine` ends with
  `.onnx` (optional `[onnx]` extra; SHA-256 pin checked before load).
- `build_runner --build-filter` with one file can delete other tracked
  `*.g.dart`; include every tracked generated file and check `git status`.
- Conflict resolution dialog needs every editable settings field in
  `entity_fields.dart` or it silently drops it.
- Documented operator flows needing real external smoke: GoTrue lockout hook,
  LPR RTSP + systemd, Wompi sandbox, Envoy XFF hops, backup drill. Leave to
  owner/hardware.
- Remaining backlog: ARC-08/10/13, EDG-04a-d, OPS-11, UI-19;
  blocked/owner decisions: SEC-07, OPS-09, ARC-09/12.
