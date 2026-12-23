# Agent memory

Durable context for any agent working on this repo. Read this first, then
`AGENTS.md` (rules) and `PROGRESS.md` (product history). Keep it short and
current: append decisions and gotchas, delete what the code now explains.

Last updated: 2026-12-22 (booking estimate, time zone, alerts, see CHANGELOG).

## Where we are

- Stack: Flutter (android + web) + self-hosted Supabase only. No FastAPI,
  Alembic, Dio, Redis or `backend/` — never reintroduce them.
- `supabase/migrations/0001..0129` are the schema owner (applied by
  `supabase-migrate`); SQL RPCs own business logic; RLS everywhere.
- Flutter: 1890 tests green (coverage 79.1% global; application 90.2%,
  domain 63.0%, infrastructure 48.0%), `flutter analyze` reports only SDK
  deprecation infos from the pinned beta channel (0 errors/warnings). Web
  build green. Deno tests for the Edge Functions: 30 green.
  `supabase/tests/run.sh` and `supabase/tests/e2e.sh` green.
- OpenSpec: multi-lot archived (`openspec/specs/parking-lots`); the only open
  item is the manual smoke for `add-parking-settings` (task 10.4).












## Batch 2026-12-22 (`0168`-`0172`)

- `whatsapp_messages.to_phone` is always international digits without `+`:
  a before-insert trigger applies `lot_phone_e164`. Compare against that form.
  `reservations`/`waitlist` keep the national number.
- GoTrue inserts `auth.users` WITHOUT `app_metadata` and updates it in the same
  transaction (`0172`). Anything read from it in `handle_auth_user` must work
  in the update branch; verify with `sh supabase/tests/bootstrap_admin.sh`.
- Accounts created between `0163` and `0172` for another lot may hold a stray
  lot 1 membership; the audit query is in `docs/database.md`.
- `public_booking_estimate` is anon and in the allowlist test; null = the
  category has no hourly tariff.
- `parking_settings.business_timezone` is validated by a trigger that must run
  after `trg_parking_settings_region` (name order).
- `ParkingSettings.businessTimezone == ''` means "unknown" (old cache) and is
  left out of `toPayload()`. New editable settings also need a `FieldSpec` in
  `core/sync/conflict/entity_fields.dart` (a test enforces it).
- `build_runner --build-filter` with ONE file deleted the other committed
  `*.g.dart`; pass a filter for every tracked `.g.dart` and check `git status`.

## Hardening batch (2026-12-09)

- Country/currency (`0161`/`0162`, `openspec/changes/add-country-currency`):
  `parking_settings.country` CO/US/BR + currency COP/USD/BRL; the currency of a
  lot with money rows is locked by trigger (`CurrencyLockedError`; SQL fixtures
  that flip it pause `trg_parking_settings_region`); Wompi and DIAN need CO+COP.
  Flutter: `Currency` carries its separators (BRL `R$ 1.234,56`), ambient
  `LotRegion` (`core/region`) next to `Money`, `PhoneRules`/`PlateRules`.
- Migrations now run to `0160` (`0160`: platform admins see every active
  lot in my_lots and pass current_lot_id for any lot; `0159`: update_vehicle_flags is
  lot-scoped via vehicle_in_current_lot; `0158`: blacklist is platform-only, guard
  trigger on `vehicles.is_blacklisted`; `0157`: feedback by access token).
- The client role is the EFFECTIVE role of the active lot
  (`EffectiveRoleCubit`, `lots/application`): router redirect uses
  `withEffectiveRole(auth.state, roles.resolve())`; widgets use
  `context.watchLotAdmin()` / `readLotAdmin()`. `ParkingApp` requires
  `roleCubit`; widget tests outside `pumpApp` use `effectiveRolesFor(auth)`.
  Never gate UI on `session.user.role` (profile headline only).
- Platform admin (`users.is_platform_admin`,
  `is_platform_admin()`, `require_platform_admin()`) is separate from lot
  admin (`lot_members.role`); `is_admin()` = platform or admin of the
  `x-lot-id` lot; `users.role` grants nothing.
- Earlier: migrations ran to `0152`. `0149` closed default privileges: every new or
  recreated function needs an explicit `grant execute`; the SQL suite fails on
  any anon-executable definer outside its allowlist.
- Money RPCs (`add_cash_movement`, `close_shift`, `adjust_shift`,
  `add_merchant_validation`, `register_pass_payment`) take a trailing
  `p_idempotency_key`; the client keeps one key per logical attempt.
- Outbox entries carry `userKey` (normalized username); entries without it
  (pre-batch) still replay for any signed-in user.
- `e2e.sh` reuses the live stack's container names: run it only when the local
  stack may be recreated. Lockout hook and LPR `--config` still need a real
  GoTrue / camera smoke.

## Hardening batch (2026-11-18)

- **Q3 closed:** `report_revenue`/`report_by_payment` `pass_revenue` and
  `pass_by_payment` ARE lot-scoped in the current body (`0114`); the assistant's
  design Q3 described the old `0024` body. A regression test
  (`reports: pass revenue is isolated per lot`) now pins the isolation: a paid
  pass in a second lot must not change lot 1's `pass_revenue`. No migration
  was needed.
- `/devices` gained the **rename** action (dialog + `update_lot_device`); the
  API/cubit existed, only the affordance was missing.
- The evidence sheet groups photos by **phase** (`Fotos de entrada` /
  `Fotos de salida`) and shows a `Comparar` button when both phases exist,
  navigating to `/damage-comparison?session=<id>`.
- CI gained the **`edge-functions`** job (`deno test --allow-env --allow-read`,
  Deno v2.6.3, no network) that the hardware wave requires.
- `integration_test/app_flow_test.dart` now exists as a wrapper around
  `test/integration/supabase_flow_test.dart` (it skips without
  `SUPABASE_URL`/`SUPABASE_ANON_KEY`), so the AGENTS section 6 command runs
  green; `integration_test` was added to `pubspec.yaml` dev_dependencies.
- Archived (specs synced), recent waves: `add-dynamic-pricing`,
  `add-loyalty-rewards`, `add-electronic-invoicing`, `add-report-assistant`,
  `add-ai-damage-comparison`, `add-device-gateway`.
- Archived on 2026-11-19 (the ten older delivered changes whose specs were
  never synced): `add-parking-settings`, `add-public-booking-captcha`,
  `add-booking-waitlist`, `add-offline-conflict-resolution`,
  `add-period-comparison-reports`, `add-occupancy-forecast`,
  `add-cash-anomaly-detection`, `add-online-payments`,
  `add-pass-auto-renewal`, `add-merchant-validations`.
  `openspec/specs` now has every capability (41 specs, all validating); only
  the three hardware changes stay active.
- Angle guidance shipped: `core/widgets/capture_guide.dart` with `AngleSlot`
  (4 corners + detail), `AngleGuideBanner`, `AngleSlotChips` and
  `showAngleIllustration` (a `CustomPainter` car outline using theme colors
  only, no hardcoded `Color(…)`). Wired into the check-in form above the photo
  strip and the exit-photo section of the settlement dialog; the guide never
  blocks capture or submission (the existing check-in/dialog suites stay
  green). `slotForIndex` clamps negatives to `frontLeft` and overflow to
  `detail`.
- Replay harness shipped: `report-assistant/replay_test.ts` iterates
  `fixtures/*.json` (question, recorded RPC output, recorded model script and
  the expected figures) and runs the real agent loop with a scripted model and
  a fake PostgREST — no network, so the CI `edge-functions` job runs it.
  Eight cases cover the design table: per-category revenue (F1), two payment
  methods (F3), percent_change between two months (F4), share_percent (F5),
  busiest hour (F6), shift cash differences (F12), the out-of-scope plate
  question with redaction (F16) and a hostile category name that must not
  change the figures (F18). The remaining 10 recorded cases and `eval:live`
  still need a manual live run with the owner's key.
- Two real bugs found by the replay fixtures and fixed:
  (1) `validateAnswer` wrongly rejected a legitimate `percent_change` figure
  because it compared the DECLARED unit (`percent`) with the leaf unit
  (`money`) of each operand; percent ops now compare leaf units only against
  each other and the computed-unit check still guards the declared unit.
  (2) The shifts tool projected a bare array, which the path grammar (keys
  first) cannot address; it now wraps the rows in `{"shifts":[...]}` so
  `shifts[0].difference` resolves.
- The harness serves two recorded bodies for the same RPC (period
  comparisons) keyed by `name|p_start_date`.
- Damage comparison replay harness: `damage-compare/replay_test.ts` +
  `fixtures/replay/*.json` push recorded model JSON through the real
  `normalise` and assert the verdict, the cheap-model downgrades and the
  sanitisation — no images and no network. Nine cases: identical sets,
  clear new damage, low-confidence downgrade, pre-existing, glare forcing
  `insufficient_evidence`, different-vehicle downgrade, the 12-finding cap,
  hostile HTML stripped from descriptions, and unknown zone/classification
  falling back to `uncertain`.
- The report-assistant replay now covers the whole design table (18 cases:
  F1-F18), all hand-authored against the recorded RPC shapes. No live key was
  needed. The damage replay now has 18 cases too (pairing, foreign photo
  ids, missing exit photo, sort order, quality caps, control-character
  stripping, malformed findings, summary truncation, unknown identity).
  The overall verdict now follows the design's safety rule: any `new` finding
  wins; otherwise an all-clear needs `same_vehicle = yes`, at least three
  covered zones (`AI_DAMAGE_MIN_COVERED_ZONES`, default 3) and no uncertain
  finding. Deno suite is 138 tests.
- `report-assistant/eval_live.ts` + `deno task eval:live` (manual, needs
  `DEEPSEEK_API_KEY`, never in CI): runs the same 18 fixtures against the
  real model, scores tool selection (expected subset of called, with
  `get_capacity_now` noise allowed), the date arguments and every figure
  value, and fails under 17/18. `eval_guard.ts` refuses without a key and
  inside CI; three tests pin the refusals.
- Damage live eval shipped: `deno task eval:damage` (manual, guarded like
  `eval:live`) reads labelled pairs from `DAMAGE_FIXTURES_DIR` (default
  `damage-compare/fixtures/pairs`, README only in the repo), runs the same
  prompt/vision/normaliser and scores with `damage-compare/eval/scoring.ts`
  (A+D false-positive budget 1, B zone hit >= 80%, zero tolerance for an
  all-clear on E/G/H). What is still missing is the owner's consented,
  plate-blurred photo pairs; the tooling is ready for them.
- The vision call was extracted to `createVision(env)` in `index.ts` so the
  function and the eval share one code path.
- `deno task eval:record` re-records a fixture's `model_script` from a live
  run; it only writes when the outcome is `ok`, and `report-assistant/eval/
  script.ts` (tested) does the swap without touching the rest of the fixture.
- Deno tasks: `test`, `eval:live`, `eval:record`, `eval:damage`, all in
  `supabase/volumes/functions/deno.jsonc`.
- `tests/bootstrap.sql` now installs pgcrypto in `extensions` before the
  migrations (the image's layout), so the suite stops hiding search_path
  bugs; migration 0001's `create extension if not exists` then no-ops. It
  also revokes the image's default grants on new tables/functions/sequences
  for `supabase_admin`, which makes the negative privilege tests pass on both
  the image and the compose cluster (they only passed on one before).
- Real bug found by the new device E2E: Supabase keeps pgcrypto in the
  `extensions` schema, so the device key functions (`search_path = public`)
  failed live with `gen_random_bytes does not exist`. `0130` sets both search
  paths; the SQL suite only passed before because its database resolved
  pgcrypto from `public`. Whenever a migration calls pgcrypto, use
  `set search_path = public, extensions`.
- `test/integration/device_gateway_test.dart` now automates the protocol
  smoke (register, time, heartbeat, replay, skew, bad key, audit events); it
  runs from `integration_test/app_flow_test.dart` and skips without env.
  Only physical boot/network retries still need hardware.
- SQL suite flakiness fixed in `rpc_test.sql`: two blocks were tied to the
  wall clock. The forecast median fixture now anchors on the most recent
  Wednesday strictly before today (the profile window is `today - 8 weeks ..
  today - 1`), and the loyalty online-cap fixture uses a fixed past daytime
  window (`09:00 -> 11:30`) instead of `now() - 3 hours`, which crossed the
  night-rate boundary and changed the fare with the hour of the run.
- Run the SQL suite against a scratch database **inside `supabase-db`**
  (the compose container, matching production grants): drop/create `sql_test`
  and run `tests/run.sh` from a `postgres:17-alpine` client on the
  `parking_management_default` network. A standalone `supabase/postgres`
  container gets the image's default grants (anon/authenticated can read and
  execute new objects), so the privilege assertions that expect
  `insufficient_privilege` fail there; the production-like compose database
  has no such default ACLs. The `payment_events` block now accepts either a
  privilege error or zero visible rows (the invariant is no rows).
- Still pending: rotate the exposed DeepSeek key (owner), the manual smokes
  (payments/passes/damage/devices), the damage fixtures 10-16 (two-photo
  pairing, extra vehicles in frame, photo caps), the `eval:live` tooling and
  the three hardware changes.

## Device gateway backend (2026-11-18, `0128`-`0129`)

- Devices are not users: `lot_devices` stores only a SHA-256 hash and a public
  12-hex prefix; the `pkd_<prefix>_<64 hex>` plaintext is returned once by
  `register_lot_device`/`rotate_lot_device_key`. Do NOT attach `record_audit()`
  to `lot_devices`; `device_events` is the audit trail and never holds a key or
  hash. Rotation resets `last_seq` and clears `offline_notified_at`.
- Auth path: `device-gateway` computes SHA-256 of `X-Device-Key`, compares it
  in constant time with `device_lookup(prefix)`, then `device_accept_request`
  checks enabled -> clock (±5 min via `max_client_clock_skew()`) -> strictly
  increasing `X-Device-Seq` -> per-device rate window. Refusals are returned as
  JSON, not raised, so the `request_rejected` event commits. `last_seen_at` and
  `last_seq` are untouched on refusal.
- `device_heartbeat` stores a JSON object <= 2048 bytes; the default offline
  threshold is 5 minutes (`parking_settings.device_offline_minutes`, 2..1440).
  `notify_offline_devices` alerts admins once per silence and writes an
  `offline` event; the next accepted request writes `online` and clears the
  marker.
- Only `/v1/time` (public) and `/v1/heartbeat` are implemented. The camera,
  barrier and sensor changes extend a route table; do not change the auth
  order. The gateway is the only device-facing function with the service key.
- Gotcha: test queries comparing an unqualified `device_id` against a
  `device_events.device_id` column are ambiguous; qualify the column or read the
  id from `current_setting`.
- Gatekeeper: migrations `0128`-`0129` applied live (offline 5 min), SQL suite
  green over `0001`-`0129`, **84 Deno tests** green, `/v1/time` answers 200.
  Flutter tests unchanged (1866).
- Flutter shipped: `/devices` (admin/deferred) with list + status, register
  with show-once key, rotate, toggle, delete confirmation (rename lives in the
  cubit/API and has no UI control yet),
  event history sheet and the offline threshold in the list header; notification
  routes for `device_offline`/`device_online`/`device_auth_failed`.
- Pending: the manual device smoke (real ESP32/Jetson with `/v1/time` and
  `/v1/heartbeat`) and the follow-up hardware changes. The registry, admin
  screen and transport are ready for them.

## LPR camera gate (wave started 2026-11-19, `0131`)

The hardware wave (`add-lpr-camera-gate`, then `add-barrier-control` and
`add-bay-sensors`) is being built software-first: the camera/Jetson is only
needed for the physical validation, not for the schema, the gateway routes or
the Flutter inbox. Progress is committed in slices; the change stays active
until the edge service exists.

- `0131_lpr_settings.sql`: `lpr_settings` (mode, thresholds, windows, default
  category, system operator), `lpr_camera_config` (one direction per camera),
  `lpr_effective_settings()` (the row or the documented defaults),
  `get_lpr_settings()` (member), `set_lpr_settings()` and
  `set_lpr_camera_direction()` (admin). Writes are security definer only; the
  table has an audit trigger and a member read policy.
- Every profile joins lot 1 automatically (`trg_add_default_lot_member`), so a
  "user from another lot" fixture must use a second lot; the LPR block does.
- The acting-user primitive (design D1) is verified in SQL: claims set with
  `set_config(..., true)` inside a security definer resolve
  `current_app_user_id()` and are restored afterwards.
- `lpr_effective_settings` uses a `row(...)` literal in table order; a SQL
  test compares its keys with `information_schema.columns` and fails when a
  column is added without updating the literal.
- `0132_lpr_ingest.sql`: `lpr_events`, `lpr_reads`, `can_read_lpr_snapshot()`
  + `lpr_snapshots_read` (the policy never calls `current_lot_id()`),
  `lpr_event_json()`, `lpr_notify()` (one notification per event and member,
  deduped), and the three service-role RPCs `device_lpr_config`,
  `device_ingest_lpr_read`, `device_lpr_attach_snapshot`.
- Ingest order matters: advisory lock per camera → device/kind/direction →
  plate and confidence → replay by `(device_id, client_ref)` → insert read →
  stale (>15 min) → low confidence → debounce (cooldown) → votes (same
  camera, unattached, window) → decision. Auto entry impersonates the system
  operator and calls `check_in` with named arguments; the claims are restored
  in both the success and the exception path (the subtransaction rollback
  would also restore them, but the explicit restore keeps it obvious).
- Decision order: blacklist → duplicate open session → assist → low automatic
  confidence → unknown plate without default category → no system operator →
  auto `check_in`; exit never writes to the session and `exit_paid` uses
  `exit_paid_window_minutes`.
- Snapshot path is exactly `lpr/<lot>/<device>/<event>.jpg`; the attach RPC
  rejects anything else, inserts `evidence_photos` when the event already has
  a session and answers `SnapshotAlreadyAttachedError` on a second PUT (the
  device treats 409 as success).
- Test gotchas: every new profile auto-joins lot 1, so an "outsider" must have
  that membership deleted; use a distinct plate per decision scenario (the
  120 s cooldown would otherwise debounce the next test); `pg_temp.lpr_triple`
  posts three reads with fresh client refs.
- `0133_lpr_operator_rpcs.sql`: `list_lpr_events` (status filter incl. `all`,
  clamp 1..200, `device_name`), `confirm_lpr_entry` (member; calls `check_in`
  as that operator with `p_idempotency_key = 'lpr-confirm:<id>'`, a corrected
  plate is normalized, attaches the snapshot as evidence and marks the event
  confirmed; a second call replays the same session), `dismiss_lpr_event`
  (pending or blocked, note ≤200 chars in `detail.note`), `expire_lpr_events`
  (pending past the lot's `pending_expire_minutes` → expired; `exit_unpaid`
  whose session closed → confirmed) and `purge_lpr_events` (deletes old reads
  and events, returns the orphan snapshot paths for the storage janitor).
- `expire_lpr_events` runs from `jobs.sh` and `notifications-cron.sh`;
  `purge_lpr_events` is called by `evidence-archive` (task 4.3), not by the
  shell loops.
- Gateway routes shipped: `routing.ts` (suffix matcher with `:name` segments,
  tested) and the three camera-only routes `GET /v1/lpr/config`,
  `POST /v1/lpr/reads` (Idempotency-Key must equal `client_ref`, 4 KiB cap)
  and `PUT /v1/lpr/events/:id/snapshot` (JPEG magic, 256 KiB cap, path built
  from the authenticated device, upload then attach, object removed when the
  attach refuses, a Storage 409 maps to `SnapshotAlreadyAttachedError`). Each
  route consumes the device sequence like the heartbeat.
- `evidence-archive` now calls `purge_lpr_events` and deletes the returned
  orphan paths (`lpr_janitor.ts`, five tests); the response adds
  `lpr_snapshots` and `lpr_deleted`.
- The device E2E now covers the whole LPR path against the live stack:
  direction, config, three reads → `assist_mode` event, upload of a 1x1 JPEG
  and the attach answer. No hardware or AI key needed.
- Flutter inbox shipped (`lib/features/lpr/`): `LprEvent`/enums, repository
  port and command, the Supabase data source (reusing the check-in session
  DTO), the polling `LprInboxCubit` (four states, single-flight submissions,
  timer cancelled on close) and `/gate` with cards, skeleton, empty/error
  states, the plate-correction dialog, the offline guard and the unpaid-exit
  shortcut to `/check-out?scan=`. The gate sits in the drawer ("Portería"):
  the bottom bar is capped at four routes.
- `0134` lets `confirm_lpr_entry` fall back to the lot's default category, so
  an unknown plate can be confirmed from the dialog without a category picker.
- `/gate-settings` shipped: `LprSettings`/`LprCamera`, the settings update
  command, `get_lpr_settings`/`set_lpr_settings`/`set_lpr_camera_direction`
  on the data source, the `LprSettingsCubit` (four states plus `NoCameras`,
  single-flight saves, direction reload) and the admin page (mode with the
  auto confirmation, two confidence sliders, three steppers, category/user
  pickers, per-camera direction, save). The page creates its three cubits so
  the router stays free of deferred-heavy imports; the route is admin-only
  and the drawer entry is "Cámara de placas".
- The gate cards show the snapshot thumbnail (`LprSnapshotThumb`, loader
  injected by the route from the repository) with the `Sin imagen`/`No image`
  placeholder on error; three widget tests cover it.
- Docs shipped: `docs/lpr-gate.md` (decision table, operator flow, settings,
  protocol, retention, rollback, limits) plus the database/architecture/
  infrastructure/project-overview/index updates. Mermaid: camera -> edge
  service -> gateway -> DB -> gate inbox.
- `edge/lpr/` started (task 7.1 done, 7.2 partial): the hardware-free core
  is implemented and tested with pytest (31 tests) — `postprocess.py`
  (confusable fold), `config.py` (strict YAML, HTTPS, 0600 secrets, engine
  hashes), `tracker.py` (greedy IoU, one read per interval, max reads, best
  crop), `outbox.py` (durable SQLite, client_ref before send, expiry/cap,
  crash test via subprocess) and `gateway.py` (seq `boot<<32|n`, replay/skew
  retries, backoff bounds, TLS always verified). No OpenCV needed for these.
- Edge additions: `capture.py` (OpenCV/GStreamer source + reconnecting
  wrapper with stall detection and a 30 s backoff reset), `sampler.py`
  (idle/active cadence, motion gate, ROI, stale), `models.py` (ports +
  fixture-driven fakes), `health.py` (heartbeat + watchdog),
  `service.py` (the loop plus snapshot upload and outbox drain) and
  `testing.py` (localhost fake gateway). `tools/fake_gateway.py` and
  `tools/export_models.sh`, systemd unit and env example are in place.
  pytest is now 43 tests, including a three-case integration test over real
  HTTP against the fake gateway (decision + snapshot, replay, outage).
- Remaining on the edge: the ONNX/TensorRT adapters, `__main__.py` and the
  recorded video fixtures (they need the owner's model shapes and
  OpenCV/TensorRT, absent here), plus the hardware validation (7.11).
  Tasks 1.1-6.4, 7.1, 7.3, 7.8 and 8.1-8.3 are checked; `openspec validate
  --strict` passes.

## Barrier control (wave started 2026-11-19, `0135`)

The next hardware wave (`add-barrier-control`) is also being built
software-first. Only the configuration slice exists so far; nothing can open a
barrier until the command/signing migrations and routes land, so lots without a
barrier are untouched.

- `0135_barrier_config.sql`: `barrier_config` (direction, paired LPR camera,
  which events may open it, the firmware timings) with a check trigger that
  requires a `barrier` device and a same-lot `camera`, an audit trigger and no
  client grants; `device_firmware` (shared with `add-bay-sensors`) and the
  private `firmware` bucket with no Storage policy (service role only);
  `list_barriers()` (member) and `set_barrier_config()` (admin, coalescing
  upsert, `p_camera_device_id = 0` clears the pairing).
- SQL block `-- barrier` covers the roundtrip, the pairing clear, every range
  and enum, a foreign camera, a non-barrier device, operators read-only, the
  trigger on direct writes, lot isolation, the table grants and the bucket.
- `0136_barrier_commands.sql`: `barrier_commands` (uuid id, nonce, source,
  status, deliveries, short TTL) and `barrier_events` (unique per device and
  client_ref), the command/event JSON, `barrier_notify` (members or admins,
  unique dedupe key) and `barrier_notify_failed`; the service-role RPCs
  `device_barrier_config`, `device_barrier_next` (oldest first, max 3
  deliveries at least 5 s apart, skips expired), `device_barrier_ack`
  (`opened`/`refused`, idempotent, refusal notifies members),
  `device_barrier_event` (idempotent; obstruction/tamper/power/fault notify
  admins once per device+event+minute) and `device_firmware_manifest`; plus
  `expire_barrier_commands` and `purge_barrier_events(365)`, wired into
  `jobs.sh` and the host cron.
- SQL block `-- barrier` (commands): config for the edge, delivery and
  redelivery rules, expired skip, ack opened/refused/idempotent, foreign
  device, event idempotency, fault audience and dedupe, expiry notifications,
  firmware manifest, purge and the grants.
- Signing: `device-gateway/signing.ts` (base64 PKCS#8 Ed25519, canonical
  `parking-barrier-v1|id|device|open|issued|expires|nonce|hold_ms|max_open_s`,
  64-byte base64 signature, missing/malformed key → `SigningUnavailableError`
  → 503). Tests cover the exact message, verification with the committed
  public key, timing changes, malformed commands and that the key is never
  logged. `edge/barrier/test/vectors/command_v1.json` is the TS↔C++ vector
  (regenerate with `UPDATE_VECTORS=1`).
- Gateway routes (in `index.ts`, matcher in `routing.ts`): `/v1/barrier/
  config`, `/commands/next` (long poll, wait clamped 0..20, 500 ms attempts,
  one poll per device, 204 when empty, signed command with the config
  timings, 503 without the key), `/commands/:id/ack` (Idempotency-Key must
  equal the id, `opened`/`refused`, 404 for a foreign command),
  `/events` (≤ 2 KiB, idempotent in SQL) and `/firmware[/:version/image]`.
  Barrier routes are barrier-only, LPR routes camera-only.
- `BARRIER_COMMAND_SIGNING_KEY` is in the compose env, `.env.example`, both
  `supabase/.env.example` and the local `.env`; generate with
  `edge/barrier/tools/gen_command_key.sh` (prints the env line and the
  firmware public key). `docker compose restart` does NOT reload env: use
  `up -d functions` after changing the key.
- The live device E2E now registers a barrier, sets its config, reads
  `/v1/barrier/config` and polls `commands/next` (204) — proving the key is
  loaded. Deno suite 179 tests.
- `0137_barrier_issue.sql`: `barrier_issue_command` (dedupes an open command,
  records `expired` + alerts when the barrier is offline), the single-barrier
  helper for the `always` rule, the online-payments hook
  (`barrier_request_exit_open`) and three triggers (`lpr_events` insert/status,
  session close, session open), each wrapped so a broken barrier never fails
  check-in/check-out. Rules: check-in event `done/confirmed` with a session,
  exit `exit_paid`, pass only with the opt-in and confidence >= 0.95, never
  for `exit_unpaid`, blacklist or duplicate session.
- `0138_barrier_operator_rpcs.sql`: richer `list_barriers` (config, in-flight
  and last command), `request_manual_barrier_open` (reason 3..200, online,
  not busy, 10/user/hour, admins notified), `get_barrier_command`,
  `list_barrier_commands` and `release_device_firmware` (platform admin,
  SHA/version validation, `ConflictError` on duplicates).
- The live device E2E now drives the whole barrier path: heartbeat → config →
  manual open → signed poll (signature, hold/max_open) → ack `executed`.
  SQL suite green over `0001`-`0138` on compose and the CI image, no
  duplicate overloads.
- Flutter `/barrier` shipped (`lib/features/barrier/`): entities/commands,
  the repository and Supabase data source, the cubit (load/open with a 1 s
  tracking poll for 40 tries, config save, history) and the page (status,
  direction, offline hint, open-with-reason dialog, live-region tracking
  banner, history sheet and the admin config sheet). Route `/barrier` for
  operators, drawer entry `Barrera`, alerts routed there, ES/EN strings and
  the error codes wired. The sheets take the cubit explicitly because the
  root navigator is above the page's provider.
- Remaining: the ESP32 firmware (`edge/barrier/`, tasks 6.x) and the physical
  validation (7.x). Tasks 1.1-5.4 and 8.1-8.3 are checked.

## LPR edge: real inference end to end (2026-12-07)

- `edge/lpr` now has a runnable service (`python -m lpr_edge`), a still source
  (PIL) and `vlm.py`, a detector/OCR over any OpenAI-compatible vision model.
  `qwen2.5vl:7b` on Ollama read a synthetic plate (`ABC123`) and the real loop
  produced a `pending` `lpr_events` row with its snapshot in storage.
- Fixed a real bug: the detector sees the ROI crop but the snapshot was cut
  with the same coordinates from the full frame. `Sampler.crop_with_origin`
  plus `Box.translate` map boxes back before cutting.
- The model sometimes answers boxes in pixels of the resized image instead of
  fractions. `box_from_item` tries both, keeps only a plate-shaped box inside
  the frame, and the detector can fall back to the whole frame (score 1.0 so
  the guess never caps the OCR confidence — a 0.3 cap made the gateway ignore
  the read as `ignored_low_confidence`).
- `__main__` must use the real clock: adding an index per still made frames
  older than `max_frame_age_s` and the service silently skipped reads 2..n.
- Latency: ~20 s per read on the 5070 with `detail: high`. `vote_window_seconds`
  defaults to 8 s, so a slow model needs `set_lpr_settings(..., 60)` to reach
  three votes; lot 1 is left at 60 for the demo. Production wants the ONNX/
  TensorRT engines.
- Registration for the demo used the admin login + `register_lot_device`
  (`camera`), then `set_lpr_camera_direction(entry)`. The app DB is the
  `parking` database inside `supabase-db` (not `postgres`).

## AI: local provider on the RTX 5070 (2026-12-07)

- The dev server now has an **RTX 5070 12 GB** (driver 620.73.04, CUDA 13.0,
  torch 2.12+cu130) and **Ollama 0.40.18** with `qwen2.5vl:7b` (vision),
  `qwen2.5:14b` (tools) and `gemma4:e4b`. The AI functions speak the
  OpenAI-compatible API, so pointing `DEEPSEEK_BASE_URL` at
  `http://host.docker.internal:11434/v1` (compose adds the host-gateway alias
  to `functions`) with a placeholder key makes both report `configured:true`
  without DeepSeek. `.env` has that block; `.env.example` documents it.
- `deno task eval:live` (and `eval:record`/`eval:damage`) were missing
  `--allow-net`: every real model call failed instantly with `AiTimeoutError`.
  Fixed; the task now reaches the provider.
- The live eval exposed two robustness gaps, fixed in `answer.ts`/`prompt.ts`:
  a tool-name `call_id` is accepted when it is unambiguous (one call of that
  tool, or several identical calls), and the prompt pins "copy the tool_use id
  character by character, never build it from the name or dates". `qwen2.5:14b`
  still fails case_01 (it invents ids and calls extra tools): keep DeepSeek for
  the assistant or try a stronger local tool model.
- `qwen2.5vl:7b` read a synthetic 640x220 plate (`ABC123`) correctly through
  `/v1/chat/completions` with `response_format: json_object` (~22 s cold; the
  Ollama process was split 86/14 CPU/GPU because other processes held ~11 GB
  of VRAM: a speech service 2.2 GB, Chrome etc.). Free VRAM or raise the GPU
  layers for local demos.
- Next local work: a plate detector for `edge/lpr` + this VLM as OCR (proof of
  concept), damage compare with a real photo pair, and the kamee_vision
  server-offload items (AA27 embedder / Bonsai) on this GPU.

## Bay sensors (wave started 2026-11-23, `0139`-`0141`)

The third hardware wave (`add-bay-sensors`) is being built software-first like
the other two. Sensors are advisory: `slot_board()`, capacity, check-in and
reservations never read them; the board merges `bay_occupancy()` separately.

- `0139_bay_sensors.sql`: `bay_sensor_settings` + `bay_sensor_effective_settings`
  (row literal; a test pins the columns), `bay_sensors` (one per hub channel,
  unique spot when mapped, check trigger for a same-lot hub/bay, audit),
  `bay_sensor_events`, `bay_mismatches` (one open per spot+kind),
  `bay_effective_state` (debounce at read time; unknown when never/stale/error)
  and `bay_health` (unmapped > never_seen > stale > fault > flapping > ok).
- `0140_bay_sensor_ingest.sql`: `device_bay_config` and `device_bay_report`
  (validate the whole batch first, lock the hub's channels in order, ignore an
  `at` not newer than `last_report_at`, store the previous effective state as
  `confirmed_state`, log one event per real change); `bay_notify`,
  `bay_sync_mismatch` (cooldown + one open row + member alert) and
  `evaluate_bay_mismatches` (per-lot advisory lock, unreliable sensors resolve
  their mismatches, grace on all three kinds, unhealthy admins alerted once
  per sensor per day unless the hub is offline); `purge_bay_sensor_events(90)`.
- `0141_bay_sensor_rpcs.sql`: `bay_occupancy` (sensors enabled, bays with
  state/health/mismatch, open mismatches), `list_bay_sensors` (flaps),
  `map_bay_sensor`/`unmap_bay_sensor` (resolve the sensor's open mismatches),
  `set_bay_sensor_threshold`, `dismiss_bay_mismatch` (note ≤ 200) and
  `get/set_bay_sensor_settings` (admin, ranges).
- Jobs: `evaluate_bay_mismatches` and `purge_bay_sensor_events` are in
  `jobs.sh` and the host cron (advice: `JOBS_INTERVAL_SECONDS=60`).
- Test gotchas: deleting a bay is refused while the lot is below its spot
  target (`car_capacity`), so the test lifts it temporarily; `parking_spots`
  has `code`, not `name`; a mapped sensor mapping to a free bay raises
  `SensorAlreadyMappedError` before the bay check.
- Gateway routes shipped: `/v1/bays/config`, `/v1/bays/report` (16 KiB,
  forwards only the channels and `full`), `/v1/bays/firmware[/:version/image]`
  for kind `sensor_hub`; camera/barrier get 403, `ChannelLimitError` maps to
  400. The live E2E registers a hub, reads the config and reports two
  channels, then `list_bay_sensors` shows the two unmapped sensors. Deno 188
  tests.
- Flutter data layer (`lib/features/bay_sensors/`): occupancy/reading/
  mismatch/sensor/settings entities, commands, the repository and Supabase
  data source (map/unmap/threshold re-read the list), the editor
  `BaySensorsCubit` (split mapped/unmapped, submissions, four states), the
  board-side `BayOccupancyCubit` (live-only: `load`, `refresh` keeps the marks
  on a failed reload, `dismiss`) and `BaySettingsCubit`, plus the DI module.
- Flutter UI shipped: `SpotCellView` takes an optional `BayReading` and paints
  an 8 px dot (tooltip + semantic label, theme tokens only); `SlotBoardCard`
  reads `BayOccupancyCubit` when the page provides it and catches
  `ProviderNotFoundException` for isolated tests; `BayAlertsCard` (above the
  board) lists and dismisses discrepancies and hides on empty/off/failure;
  `BaySensorSection` in the bay editor (map/unmap/threshold, operator
  read-only); `BaySettingsSheet` behind the `/spots` app-bar action (admins).
  `NumberStepper` (`core/widgets`) is shared with the barrier config sheet.
- Why a separate cubit: the dashboard snapshot is cached in Hive and the sensor
  layer must stay live-only; a sensor failure must not blank the board.
- Gotchas: the edit sheet lives above the page provider, so the cubits are
  passed explicitly (`_EditSpotSheet(sensors: ...)`); a `ListTile` key does not
  make its trailing button tappable in widget tests — put the key on the
  button. ARB keys `bay*`; domain errors `Sensor*`/`Mismatch*`/`ChannelLimit`
  are in `_domainCodes` and `failure_messages`.
- Next: the hub firmware (wave 6) and the physical pilot. Tasks 1.1-5.5 and
  7.1-7.3 are done.

## P2 batch (2026-12-15) — layering

- **ARC-01**: home presentation no longer touches `ReservationRepository`.
  `SpotHoldsCubit` (`reservations/application/spot_holds_cubit.dart`) matches
  the hold (plate + expiry within a minute, else plate) and releases it; the
  sheet reads the cubit via `showHoldSheet` (optional, so tests without it stay
  read-only). Removed the repository parameter from 11 home files and 11
  entries from the architecture test's `knownViolations` (34 left: ARC-02/03).
  `printer`-style pattern gotcha: `case final Type(:final x)` is invalid; use
  `case Type(:final x)`.

## P2 batch (2026-12-15)

- **Review findings closed**: `ALLOWED_ORIGINS` and `VAPID_*` are now passed to
  the `functions` container (compose) and documented in `.env.example` /
  `docs/infrastructure.md`; a lock screen wrong PIN counts in the stored
  verifier (`username\nencoded\nfailures`) across restarts and erases it
  after 5 failures (`LocalPinVerifier.maxFailures`, must reconnect online);
  `add-country-currency` archived with `openspec archive`.
- **ARC-06**: `cancel_subscriptions`, `close_sinks` and `discarded_futures` are
  enabled in `analysis_options.yaml` with 0 findings. Side effects (cubit
  loads, navigation, haptics, clipboard, SemanticsService) are wrapped in
  `unawaited(...)`; `PrinterCubit.close`, `ReportAssistantCubit.close` and the
  notifications `StreamController.onCancel` now await their shutdown.
- **ARC-07**: `test/architecture/layer_rules_test.dart` enforces the dependency
  rule (no infrastructure in application/presentation, no serviceLocator or
  domain/repositories in presentation, pure-Dart domain). 44 existing
  violations live in `knownViolations` with their backlog task (ARC-01/02/03);
  the test fails on a new violation or a stale entry.

## P2 batch (2026-12-10)

- **UI-05/06/07**: `ErrorBanner` (`core/widgets`) replaces
  `BookingErrorBanner` and `FeedbackInlineError`; `ErrorState.compact` is the
  card-sized error (the occupancy card dropped `_OccupancyFailure`);
  `CopyableCode` is the large-code-with-copy widget the booking confirmation
  uses (keys `booking_code`/`booking_copy_code` kept).
- **I18N-02** (`0167`): an `after update of currency` trigger on
  `parking_settings` resets `anomaly_settings.shortage_min_amount` and
  `adjustment_min_amount` (COP 5000/1000, BRL 2500/500, USD 500/100) and
  creates the row when missing. No other lot settings table holds money.
## Backlog P1 batch (2026-12-10)

- **SEC-01**: every Hive box goes through `openEncryptedBox`
  (`lib/core/storage/hive_encryption.dart`) with a `HiveAesCipher` key from the
  platform secret store (`SecureStorageHiveKeyProvider(PlatformSecretStore())`,
  key `hive_key_v1`). A plain box is migrated in place (read entries, delete
  the plain file, write the encrypted box, verify the count; any failure
  rewrites the plain box). A wrong key raises `HiveEncryptionError` and never
  deletes data. `HiveVault` is configured in `injection.dart` before the first
  box opens; without a vault (isolated tests, CLI) `openEncryptedBox` opens
  plain. Web on an insecure origin gets `HiveKeyUnavailable` and the vault
  falls back to plain boxes, logged once.
- Gotcha: migration keeps entries in memory, so a crash in the few ms between
  deleting the plain file and flushing the encrypted one loses that box; the
  app then starts with empty caches (the server is the source of truth) and the
  key still protects everything else.
- Tests: `test/core/storage/hive_encryption_test.dart` (key generated once,
  plain fallback, migration with data, outbox key order, wrong key fails
  closed, failed key read leaves the box alone).


- **SEC-11** (`0166`): `open_shift` now takes `p_idempotency_key` as the last
  parameter (drop + recreate, no overload), replays with `claim_idempotent`
  and stores with `remember_idempotent`; the shift cubit keys `open|float`, so
  a retry after a timeout returns the same shift.
- **SEC-12**: the in-progress guard moved into `_submit` of the monthly-pass
  cubit, so create/update/renew/delete are single-flight (collect kept its
  earlier check to avoid generating a key for a dropped tap).
  `renewedPeriod()` is end-date based while the pass is active; it only falls
  back to "today" when the pass already expired.
- **OPS-06**: coverage 80.2 global / 90.9 application / 63.8 domain / 51.2
  infrastructure; floors raised to 80 / 90 / 63 / 51.


- **SEC-03** (`0163`): `handle_auth_user` sets a transaction-local
  `app.initial_lot_id` from `app_metadata.initial_lot_id` (service role only)
  and `add_default_lot_member` uses it, so a user created for lot N never joins
  lot 1. `admin-users` no longer deletes the default membership; the payload
  lives in `newUserAuthPayload` (`policy.ts`). Gotcha: `set_config` overwrites
  `FOUND`, so the insert's `if not found` must be checked before resetting it.
- **SEC-04** (`0164`): Storage strips `x-lot-id`, so `is_admin()` is false
  there for lot admins and the branding write policy only admitted platform
  admins. `can_manage_branding(name)` decides from `lot_members` and the object
  name (`logo_<id>`/`cover_<id>`); the policy uses it. The RPCs
  (`set_branding_logo`) still need the header, which PostgREST forwards.
- **SEC-02** (`0165`): vehicles are global and any lot admin could PATCH them.
  `update_vehicle_details(p_id, p_patch jsonb, p_base_version)` requires an
  admin, requires the vehicle to have a session, pass or active/used hold in
  the caller's lot (platform admins pass), checks `version` and returns the
  row; the UPDATE grant and `vehicles_admin_write` are gone. The JSON patch
  keeps "absent = keep" and "null = clear" distinct, unlike typed params.
  `mapSupabaseError` now returns `VersionConflictFailure` for that error code
  (the RPC raises it server-side; the repository parks it).
- **OPS-08**: the `eval`/`push-dispatch` type error was a `Uint8Array` over
  `ArrayBufferLike`; `pemToBytes` now builds it over an explicit `ArrayBuffer`.
- **OPS-10**: `GeneratedPluginRegistrant.java` is generated and ignored
  (`android/.gitignore`), never tracked; a stale one (after a debug build or a
  dependency change) breaks the release APK. `tool/run-android.sh` runs
  `flutter pub get` first and both quickstarts document it.
- SQL suite gotcha: a DO block that needs a JWT claim uses
  `perform set_config('request.jwt.claim.sub', <uuid>::text, true)`, not
  `set local` (PL/pgSQL reads the bare identifier as a variable).

## Firmware: `edge/common/device_core` (2026-12-07)

- PlatformIO **is** installed now (`/usr/bin/pio`, `~/.platformio` with
  `espressif32` and, added today, `platform-native`). `pio test -e native`
  works offline; the ESP-IDF toolchain for a real build still needs the
  `espressif32` + IDF packages for the S3 (`pio run -e esp32s3` untested).
- `edge/common/device_core` is the first firmware slice: `ports.h` (`Clock`,
  `Storage`, `Rng`), `backoff` (base 1 s, ×2, cap 30 s, ±20 % jitter, `reset()`
  after a success) and `seq_counter` (`seq = (boot << 32) | n`, boot persisted
  and incremented in `begin()` before the first send, 21-bit boot ceiling to
  stay a JS safe integer, `adopt(last_seq)` after a `DeviceReplayError`).
  13 host tests, `-Wall -Wextra -Werror`.
- The barrier firmware does not exist yet, so nothing was "moved": both waves
  (barrier and hub) will consume this core.
- Next firmware slices: `edge/bay-hub/lib/hub_core` (channel filter with
  hysteresis and `stable_ms`, report builder, change ring buffer, Modbus CRC,
  config parsing, OTA policy), then the ESP-IDF drivers.

## Damage comparison backend (2026-11-18, `0127`)

- Owner approved sending **vehicle photos** to DeepSeek for this advisory
  comparison; the key is the same server-only `DEEPSEEK_API_KEY`.
- `evidence_photos.phase` (`entry`/`exit`, default entry) + `add_exit_evidence`
  (1..5, idempotent per session/path, `require_evidence_object`, never touches
  `check_out`). Existing `photo_count` readers now include exit photos.
- `damage_comparisons`/`damage_findings`; results are written ONLY by
  `store_damage_comparison`/`fail_damage_comparison`, granted to `service_role`.
  An operator cannot call them, so an AI finding cannot be forged. The Edge
  `store.ts` is the only file that reads `SUPABASE_SERVICE_ROLE_KEY`.
- `begin_damage_comparison` expires a pending run older than 3 minutes, caps
  each set at 8 (default 5), needs both sets and gives an operator one run
  (admin can re-run). `get_damage_comparison` returns the latest/requested run,
  findings ordered by position and a `stale` flag when the photo counts changed.
- `review_damage_finding`: confirm/dismiss require a 3..400 character note and
  write an `audit_log` row; re-open is admin-only. The comparison never changes
  `amount_charged`, `discount_amount` or `vehicles.is_blacklisted`.
- `damage-compare` Edge Function: caller-scoped begin, Storage render at 1024 px
  (caller JWT), DeepSeek vision (`image_url`, JSON output), code-side
  normalisation (unsupported `new` -> `uncertain` when a photo pair, confidence
  or same-vehicle confirmation is missing; 12-finding cap; overall verdict
  computed in code) and service-role store. It reserves `damage_compare` in the
  shared budget (seed 60 requests / 1.2M tokens) before beginning.
- Gotchas: the owner's `get_damage_comparison` query uses a nested subquery to
  return a pending run only when it is the latest; `require_evidence_object`
  also rejects a path already used by ANY session, so the app must retry with
  the same paths only (our own retry is skipped before that check).
- Gatekeeper (2026-11-18): migration `0127` applied live (`damage_compare` seed
  60/1.2M), SQL suite green over `0001`-`0127`, **79 Deno tests** green, the
  function answers 200 `{configured:false}` without a key. Flutter tests are
  unchanged (1840).
- Flutter shipped: `evidence_photos.phase` parsing, exit-photo capture in the
  settlement dialog (online only), `AttachExitEvidence` upload after a
  successful online check-out (409 retry is success, same `clientRef`), and the
  `/damage-comparison` page (operator route) with the advisory banner, verdict,
  findings, confirm/dismiss note dialog, admin re-run and the four states.
- Pending: the angle guidance (capture guide, check-in/out chips), the evidence
  sheet phase grouping/compare button, the 16 replay fixtures and live eval,
  and the manual photo smoke. They are UI-only; the backend is complete.

## Report assistant (2026-11-18, `0126`)

- **Provider decision (owner, 2026-11-18):** DeepSeek instead of Anthropic.
  `_shared/ai` exposes a provider-neutral `ModelClient`; `deepseek.ts` talks the
  OpenAI-compatible `/chat/completions` API with function calling. There is no
  `@anthropic-ai/sdk`, no `cache_control`/`effort` and no refusal-fallback beta;
  schema strictness is enforced in code (the model's `submit_answer` is fully
  validated). `DEEPSEEK_API_KEY` + `DEEPSEEK_BASE_URL` +
  `DEEPSEEK_MODEL_REPORT_ASSISTANT` are server-only. Keep the design's
  ASSUMPTION about third-party processing (now DeepSeek) pending the owner's
  written sign-off.
- The API key that was shared in plain text during implementation must be
  rotated; it is not written to any tracked file, test or log.
- Inert behaviour: no key -> `mode=status` answers `{configured:false}` and
  `mode=ask` answers 503 `AiUnavailableError` **before** reserving or calling
  out (`ai_requests` stays empty).
- Tools execute with the caller's `Authorization` + `x-lot-id` over
  `GET /rest/v1/rpc/<name>`; the function never reads
  `SUPABASE_SERVICE_ROLE_KEY`. PostgREST runs the stable RPC in a read-only
  transaction, so a registry mistake still cannot write.
- The model never types numbers: it submits figure recipes (`call_id` + path);
  the Edge Function resolves them from the projected RPC JSON with BigInt math
  (`value`/`sum`/`difference`/`percent_change`/`share_percent`, half away from
  zero) and the Flutter `FigureVerifier` recomputes every figure from its raw
  sources. A digit in prose (other than a four-digit year) triggers one repair
  turn and otherwise `AiAnswerInvalidError`.
- Tool allowlist: revenue, hourly traffic, reservations, WhatsApp, occupancy,
  capacity, today, daily trend, shifts. `report_revenue_all`, `session_records`,
  `vehicle_history` and `list_audit_log` are registered disabled
  (cross-lot/PII). Projection drops `discount_audit`, shift `notes`/operator id
  and lot ids; the question is redacted (plates, long digits, emails).
- Budget: `ai_budget_reserve` takes `pg_advisory_xact_lock(hashtext('ai_budget'),
  lot)`, counts today's rows in the lot timezone (reserved rows count their
  reservation), and raises `AiBudgetExceededError`. A crashed request keeps its
  reservation until the day ends (conservative). `ai_usage_record` only closes
  the caller's own reserved row.
- Gotchas: the Edge runtime serves the new function without restarting the
  `functions` container (it mounts the folder), so the live status call returned
  200 `{configured:false}` immediately. `report_revenue.pass_revenue` still has
  no lot predicate (design Q3); the assistant reports it as returned.
- Deviations/pending from the task list: the 18 replay fixtures + live eval
  tooling (tasks 3.7/3.8) and the temporary `hello-ai` SSE spike (2.6) were not
  added; their deterministic coverage lives in the unit/handler tests instead.
  The CI `edge-functions` job was not added. The full-page a11y/text-contrast
  cases and the manual live smoke (8.5) remain pending.
- Gatekeeper (2026-11-18): migration `0126` applied live (budget 100/1M, one
  reserved smoke row; purged), **1840 Flutter tests** green, coverage 79.1%
  global / 90.4% application, `flutter analyze` clean, SQL suite green over
  `0001`-`0126`, **73 Deno tests** green, web release + web-public + debug APK
  built. Live function status without a key: 200 `{configured:false}`.


### Damage comparison provider decision (2026-11-18)

The owner approved sending **vehicle photos** to DeepSeek for the advisory
damage comparison (`add-ai-damage-comparison`). DeepSeek's chat API accepts
image content parts (`image_url` with `detail: low|high|original`) on
`deepseek-flash`, so the change can reuse `DEEPSEEK_API_KEY` and `_shared/ai`
without Anthropic. This is a stronger privacy decision than the report
assistant (photos may show plates, people and the surroundings): the banner,
the privacy note and the retention rules of the design remain mandatory, and
the feature stays inert without the key. Implementation starts with migration
`0127_damage_comparison.sql` (exit evidence phase + comparison tables/RPCs),
then the `damage-compare` Edge Function, then the Flutter exit-photo and
review flows.

## Electronic invoicing (2026-11-18, `0124`-`0125`)

- **Decision 0.2 (recorded as required):** the change ships with `mode = 'off'`
  and every DIAN rule flagged ASSUMPTION. The owner/accountant has NOT confirmed
  the document type, IVA rate, codes, resolution fields, CUFE/CUDE, QR format
  or retention; do not switch a production lot away from `off` until they do.
  The generic REST adapter is a placeholder for a real "proveedor tecnologico".
- Issuance is **separate from `check_out`**: the page/request or the cron
  sweeper calls `issue_fiscal_document` after the money is settled. `check_out`
  keeps its 11 arguments and offline replays are untouched. A failure never
  delays the receipt (the use case swallows `Failure` and returns null).
- `mode` semantics: `off` creates nothing; `on_request` issues only when the
  operator/admin asks; `always` also lets `enqueue_pending_fiscal_documents`
  issue a default POS for paid sessions/pass charges older than 10 minutes
  (offline check-outs and forgotten clicks). `started_at` is stamped once, when
  the mode first leaves `off`, and sources closed/paid before it are refused.
- Numbering is gap-free: `next_fiscal_number` locks the active resolution
  `for update` and increments inside the issuing transaction, so a rollback
  releases the number. One active resolution per `(lot, doc_type)`; saving a new
  one deactivates the previous. Expired/exhausted/missing resolutions raise
  their typed errors before any row is written.
- Documents are immutable once numbered (`guard_fiscal_document`): number,
  prefix, lot, source, amounts, tax, `issued_at` and `related_document_id`
  never change; customer columns only while `rejected`/`failed` (through
  `retry_fiscal_document`). There is no delete grant. Accepted credit notes
  stamp `voided_at` on the original and free the source for a new document.
- Tax (single rule per lot): prices are tax-inclusive, so
  `tax_base = round(total * 10000 / (10000 + rate_bps))`,
  `tax = total - tax_base`, `gross = total + discount`. Totals always equal what
  the customer paid; there is no per-category rate, withholding or tax engine.
- Outbox: `pending -> sent -> accepted`, `rejected` or `failed` (8 transient
  attempts, backoff `1,5,15,60,240,240,240` minutes). `claim_fiscal_documents`
  uses `for update skip locked`, a 5-minute lease and increments `attempts`;
  `record_fiscal_result` clears the lease on every outcome, stores CUFE/QR and
  notifies admins on `rejected`/`failed` (deduped per document, status, user).
- Privacy: customer name/document/email are PII. Only lot admins can select the
  tables; operators use `fiscal_document_for_session`, which returns the number,
  status, CUFE/QR and amounts only. No fiscal function is granted to `anon`.
- Security boundary: the provider token lives only in the `functions` env
  (`FISCAL_PROVIDER_URL/TOKEN/ENV/TIMEOUT_MS`), never in SQL, the client or a
  log line. `fiscal-dispatch` is service-role only and answers
  `{configured:false}` without credentials.
- Gotchas: `fiscal_settings` has a PK on `lot_id` (one row per site) but it is
  NOT in the versioned set (no offline edits). A monthly pass already gets a
  pending payment row from its trigger, so issuing fixtures must update that
  row, not insert a second one. PL/pgSQL variable/column shadowing (`doc_type`,
  `status`, `plate`) bit twice; all variables are `*_value`/`*_kind`.
- Flutter: the check-out dialog shows the fiscal section only when the lot is
  enabled and the device is online; the pass-payment dialog reuses the same
  form; the history reprint loads `fiscal_document_for_session` (pending label
  until accepted) and offers "Emitir factura electrónica". `/invoicing` is
  deferred and admin-only (not in `operatorRoutes`).
- Gatekeeper (2026-11-18): migrations `0124`-`0125` applied live (mode off, no
  resolutions, tax 1900), **1797 tests** green, coverage 79.1% global,
  `flutter analyze` clean, SQL suite green over `0001`-`0125`, **49 Deno tests**
  green, web release + web-public + debug APK built. Live smoke:
  `fiscal_config` -> `{"mode":"off", ...}`, `get_fiscal_settings` -> off,
  sweeper 0, claim queue empty, document list empty.
- Pending: the real habilitacion smoke with the provider (task 7.2) needs the
  owner's credentials, and the legal confirmation of every ASSUMPTION; the
  manual two-device fiscal receipt smoke is also unrun. `integration_test/
  app_flow_test.dart` still does not exist (reported, not invented).

## Loyalty rewards (2026-11-18, `0122`-`0123`)

- Accrual and redemption live in `trg_loyalty_session_closed` (AFTER UPDATE of
  `status`, `open -> closed`), so `check_out` stays at 11 arguments. The
  trigger sees the final stored row (`amount_charged`, `payment_method`,
  `lost_ticket`, `fare_adjustments`, `exit_time`); the merchant-validation
  updates happen in the same transaction before the trigger's statement ends.
- The trigger **never blocks a check-out**: steps 2-6 sit in a block whose
  `exception when others` writes a `skipped(error)` visit (itself guarded) and
  raises a warning. A test installs a `check (false) not valid` constraint to
  prove the session still closes.
- The reward is a line of `fare_quote` computed by `fare_reward_step` (the
  no-op hook of `add-merchant-validations`, replaced with the same signature).
  Order: tariff -> pricing -> merchant lines -> reward -> manual discount. The
  hook only reads: the preview must have no side effect.
- Value: `free_stay` is the running amount (or its `max_amount`), `fixed_amount`
  is its snapshot; then capped to `greatest(R - online_paid_amount, 0)` so a
  reward never subsidises money already paid online. A zero result is skipped
  with reason `zero` and the reward stays `available` (this deliberately
  overrides the design's earlier `p_running <= 0` short-circuit; the worked
  example F7 expects `zero`).
- Modes: `auto` applies unless the session's `loyalty_choice = 'skip'`;
  `operator` applies only on `'redeem'` (null -> `operator_choice_pending`).
  `choose_loyalty_redemption` stores the choice before check-out; `auto` is
  stored as NULL. A skipped reward does not make the visit a redeeming visit.
- Anti-abuse: one counted visit per plate per business day (`exit_time` in the
  lot timezone), paid-only (`amount_charged > 0` and >= `loyalty_min_amount`),
  minimum minutes, pass/lost/exempt excluded, a redeeming visit does not count.
  The plate key is `pg_advisory_xact_lock(hashtext('loyalty:' || lot || ':' ||
  plate))`, so two concurrent closes cannot double count.
- Progress is a counter, the ledger is the audit: `loyalty_accounts.progress`
  (0..N-1), `loyalty_visits` explains every number. A reward snapshots kind and
  value at earn time, so later settings changes do not inflate or cheat old
  rewards. Settings changes of N apply from the next counted visit.
- `loyalty_reverse_visit` is internal (no void feature exists today). A reward
  redeemed by the reversed session is restored only before expiry (else it
  becomes `expired`); a still-available earned reward goes `reversed` and
  progress returns to `N-1`; a reward already redeemed is KEPT (no clawback) and
  progress is unchanged. Reversal never mints a reward.
- One policy per loyalty table, admin of the active lot only; operators read
  counts through `loyalty_plate_status`. No grant to `anon`, no public page:
  a plate plus visits is personal data.
- `anomaly_zero_charge_excluded` is type-agnostic (sum of `fare_adjustments`
  equals `gross_amount`), so a free-stay reward explains a zero charge without
  touching that function. `add-electronic-invoicing` must compute its discount
  as `gross_amount - amount_charged` (rule A.10) when it lands.
- Jobs: `jobs.sh` and `notifications-cron.sh` now call
  `loyalty_expire_rewards()` (granted to `service_role`; `jobs.sh` connects as
  postgres). Append only, no reordering.
- Test gotchas: PL/pgSQL variables shadowing column names (`plate`,
  `business_day`, `status`, `progress`) raise "column reference is ambiguous";
  all trigger/hook/RPC variables use `*_value`/`*_count` names. The SQL suite
  appends the loyalty blocks before the final `rollback;` and uses direct
  `update ... set status = 'closed', exit_time = ...` to backdate business days
  (check_out caps a replayed exit at 12 h). A past entry is an offline pricing
  replay, so a "surcharge" test needs a recent entry or an explicit lock.
- Flutter: `LoyaltyStatusCubit` (check-in chip; short plates and
  `NetworkFailure` hide it, stale answers are dropped) and `LoyaltyAdminCubit`
  (program/members/report). `/loyalty` is deferred and admin-only (NOT added to
  `operatorRoutes`). The check-in chip and the check-out reward section are
  registered only when the DI module is present, so isolated tests and the
  public pages work without it.
- Gatekeeper (2026-11-18): migrations `0122`-`0123` applied live (program off,
  5 visits, free stay, auto, 90 days), **1727 tests** green, coverage 79.1%
  global, `flutter analyze` clean, SQL suite green over `0001`-`0123`, Deno 30
  green, web release + debug APK built. Live smoke: `loyalty_plate_status`
  answers `{"enabled": false}`, settings report 5/90, `loyalty_expire_rewards`
  0, report and members list answer empty shapes.
- Pending: the manual reward smoke with two devices and a real promotion to
  `available` (tasks 8.3/9.3 remain unchecked where they need a device), the
  check-out receipt prints progress only when the plate status was loaded in
  time (no blocking spinner), and the design's open questions (N/kind defaults,
  pass days counting, operator vs auto default, stacking default, replay expiry,
  retention, void balance, one visit per day vs per exit) stay with the owner.

## Dynamic pricing (2026-11-18, `0120`-`0121`)

- The lock is written by a **BEFORE INSERT trigger** on `parking_sessions`
  (`lock_session_price`), not by `check_in`: the 11-argument signature stays
  intact and offline replays are covered. `pricing_lock` is immutable
  afterwards (`PricingLockImmutableError`).
- `fare_pricing_step` is the hook owned by `add-merchant-validations`; this
  change only replaces its body (`create or replace`, same signature). It reads
  the stored lock and never settings/rules, so previews, check-out, the public
  page and a reprint agree forever.
- Rule selection: highest priority, lowest id; one winner (no stacking).
  `priced = round_half_up(base * multiplier_bps / 10000) + surcharge`, clamped
  to the floor/ceiling snapshot, then rounded to `round_to` (last).
- Occupancy = `floor(100 * (open + active holds of the group) / capacity)`,
  capacity from drawn active bays or `usable_capacity`; `heavy` is unknown and
  never matches an occupancy band. Windows use the lot timezone; an overnight
  window's after-midnight part uses the previous weekday bit.
- Offline (entry older than 5 minutes): only a lock whose hourly price is `<=`
  the tariff is kept (`source = 'offline'`); surcharges are dropped.
  A public hold stores its own lock (identity when nothing matched) and the
  session keeps the cheaper of hold and current at the hourly reference; an
  identity winner stores no lock.
- `public_availability` was already a wrapper since `0109`, so this is Case A:
  the wrapper now calls `pricing_decorate_availability` before adding the
  forecast block. The forecast change must NOT rename again.
- Test gotcha: the merchant test `quote: hook replaced is honoured` used to
  restore a hardcoded no-op body; it now captures `pg_get_functiondef` first and
  re-executes it, otherwise it silently removed the dynamic-pricing hook.
- Test gotcha: a pricing test that inserts a session with an entry older than
  5 minutes is an *offline* entry and correctly gets no surcharge; use a recent
  entry (or write the lock explicitly) to test a surcharge.
- Settings columns live in `parking_settings` (versioned); `pricing_rules` is
  NOT versioned and never enters the outbox (admin CRUD is online only).
- Gatekeeper (2026-11-18): migrations `0120`-`0121` applied live (switch off,
  floor 10000, ceiling 15000, round 1), **1656 tests** green, coverage 79.0%
  global, `flutter analyze` clean, SQL suite green over `0001`-`0121`, web
  release + debug APK built. Live smoke: `public_availability(1)` answers
  `pricing.enabled = false` and keeps `hourly_amount`; `pricing_apply` with a
  12000 lock on 9000 returns 10800.
- Pending: the manual two-device smoke (task 5.4), the public booking
  "usual price" line and the history reprint rate line (wired in the design but
  not implemented in this batch); the owner's open questions (ceilings,
  stacking, holds locking cheap rates).

## Merchant agreements (2026-11-17, `0117`-`0119`)

- `fare_quote(session, exit, discount, lost)` is now the **only** composer of
  what a session owes: base fare → `fare_pricing_step` → pending merchant
  lines → `fare_reward_step` → manual discount. `check_out`,
  `check_out_preview` and `public_session_summary` call it; do not re-implement
  the order anywhere. `check_out` stores `gross_amount` (after pricing, before
  benefits) and `fare_adjustments`; `discount_amount` stays the MANUAL part.
- The two hooks are the merge points: `add-dynamic-pricing` replaces
  `fare_pricing_step` and `add-loyalty-rewards` replaces `fare_reward_step`
  with `create or replace` (same signature). Never re-declare `fare_quote` in
  those changes.
- Merchants are **not** a role: the public page is `/validate?m=<48-hex>`
  (token) + the 6-digit PIN. `merchants` is audited and readable by the lot
  staff; `merchant_credentials` has RLS with no policy and no grant, and
  `record_audit` only strips a column named `pin_hash`, so NEVER put a hash in
  `merchants`.
- A wrong PIN must NOT raise: `merchant_validate` returns
  `{status: invalid_pin}` / `{status: locked}` so the failure counter is
  committed (a raise would roll it back). Five wrong PINs lock for 15 minutes;
  the admin resets.
- Tokens are `gen_random_bytes(24)` hashed with SHA-256 (`merchant_hash_token`);
  the PIN is generated by the server (bcrypt). Both are returned exactly once;
  a PIN reset keeps the token, a rotation replaces it.
- A validation is one row per (merchant, session), created while the session is
  open, **applied at check-out**: `terms` is a snapshot, so editing or deleting
  a merchant cannot rewrite a promise. Caps and the per-vehicle limit are
  checked under `pg_advisory_xact_lock('merchant_validation', merchant)`.
- Benefit rules: `percentage` rounds half up; `fixed_amount` fixed;
  `free_minutes` shortens the stay and re-bills it (lumpy: a 30-minute benefit
  saves money only when the shortened stay crosses an hour boundary — open
  question for the owner). Every line is capped by the running amount and
  `max_amount`. `merchant_max_per_session` (0..5) lives in `parking_settings`,
  which is versioned; the Flutter entity deliberately does not include it.
- Pass holders and lost tickets **forfeit** validations (no line); a zero
  benefit forfeits too. The desk path records `created_by`, the public one has
  a null actor; both are audited.
- `anomaly_zero_charge_excluded` now explains a zero charge when
  `gross_amount > 0`, `discount_amount = 0` and the lines sum to the gross, so
  merchants (and later rewards) stop being flagged. Do not redefine it in
  those later changes.
- Flutter: `core/fare` (`FareQuote`, `FareAdjustment`), `features/merchants`
  (`/merchants` deferred admin page, `/validate` public page, desk section in
  the settlement dialog). The desk section is hidden offline (a failing
  `listActive` just hides it), for pass holders and for lost tickets; an
  operator can apply but not remove (`canRevoke` is admin-only).
- Receipts (screen/PDF/thermal), the vehicle history session and the public
  summary print `grossAmount` + one benefit row per adjustment.
- Gotcha: two dialogs owned their `TextEditingController` and disposed it right
  after `await showDialog`, which crashes during the exit animation; the revoke
  and policy prompts are StatefulWidgets that own the controller.
- Gotcha: `constraint merchant_validations_source_check` collided with the
  implicit check name of the `source` column — it is
  `merchant_validations_actor_check` now.
- Gotcha: `lpad` needs text, so the PIN cast goes through `::text`; and any
  `RAISE` message containing `%` must escape it (`%%`) or use a word.
- Gatekeeper (2026-11-17): migrations `0117`-`0119` applied live, **1601
  tests** green, coverage 79.2% global, `flutter analyze` clean, SQL suite
  green over `0001`-`0119`, Deno 30 green, web release + debug APK built and
  `build/web-public` republished. Live smoke: anon `merchant_portal` with an
  unknown token -> `null`, `merchant_validate` -> `MerchantNotFoundError`,
  `merchant_hash_token` 64 hex chars and `fare_quote` answers on a live open
  session.
- Pending: the owner's open questions (free-minutes lumpiness, courtesy by
  operators, settlement basis, printable QR sticker) and the manual smoke with
  two devices (task 6.2 of the change).

## Pass auto-renewal (2026-11-17, `0115`-`0116`)

- An offer is **not** a pass: `pass_renewal_offers` freezes the next period and
  amount behind a 192-bit token, and the child pass is created only when
  `settle_pass_renewal` runs after an approved payment. An early pass would let
  the customer park free from its start date (`has_pass` only reads dates).
- Three switches again: `pass_renewal_enabled` (reminders),
  `pass_renewal_payment_links` (the link; CHECK requires
  `online_payments_enabled` and `currency = 'COP'`) and `whatsapp_auto`. Keys
  are invisible to SQL: with the link on and keys missing, the page says
  "renew at the desk" (fail soft).
- Cadence is text (`'7,3,1'`) validated by a regex; SQL picks the smallest
  `d >= days_left` and dedupes with `pass_renewal:<offer>:<d>` (or
  `pass_reminder:<pass>:<end>:<d>` without links). A late cron run sends the
  nearest missed window once, never a burst. Passes ended more than 3 days ago
  are not nudged.
- `queue_pass_renewal_reminders` also deactivates ended parents that already
  have a child: `renew_monthly_passes` never revisits them. It never touches a
  pass whose dates still cover today. Never use `current_lot_id()` in it.
- Settlement is idempotent: (a) no child -> create it and mark its pending
  charge paid `online` (`paid_by`/`shift_id` null, so cash reconciliation is
  untouched); (b) the expiry job already created the child -> pay that charge,
  create nothing; (c) offer already paid or the child was already paid by cash
  -> `late_closed` + `online_payment_review` for the admins. The parent pass is
  locked and a `unique_violation` on `renewed_from_id` adopts the racing child.
- Period rule: `start = greatest(offer.period_start, lot today)`, month-aware
  end via `pass_period_months`. ASSUMPTION: a late payment is not retroactive;
  the owner must confirm.
- `settle_payment_intent` returns the pass outcome in `kind` (`applied` /
  `late_closed` / `ignored`) so `apply_payment_event` (unchanged) records a
  valid `payment_events.outcome`. Do not return `kind = 'pass'` there.
- `whatsapp_messages` gained `button_param` and a unique `dedupe_key` (partial
  index); `queue_whatsapp_message` is the internal dedupe-aware helper (the
  cron has no actor and no lot header). The dispatcher appends the URL button
  only when `button_param` exists; the base URL lives in the approved Meta
  template. `whatsapp-dispatch` is versioned in git now.
- Public page `/renew?t=<48 hex>`: masked plate, period and amount only;
  polling every 3 s up to 180 s until `paid`. `renewPath` is public in
  `authRedirect` and is not an operator route.
- Gotcha: the page starts polling right after the first load of an open offer
  (the redirect back is the same URL), so widget tests must use `pump()`, not
  `pumpAndSettle()`, exactly like the pay-online panel.
- Gotcha: anon cannot read `pass_renewal_offers`; tests that need a token must
  read it as the owner (`set_config`) before `set local role anon`.
- Jobs: `run queue_pass_renewal_reminders` in `jobs.sh` and the matching psql
  line in `notifications-cron.sh`.
- Meta template the owner must create/approve: `pass_renewal_link`, es, body
  "Hola {{1}}, la mensualidad del vehículo {{2}} vence el {{3}}. Renuévala por
  {{4}} aquí:" plus a URL button `https://<APP_URL>/renew?t={{1}}`.
- Gatekeeper (2026-11-17): migrations `0115`-`0116` applied live (flags off),
  **1544 tests** green, coverage 80.1% global, `flutter analyze` clean, SQL
  suite green over `0001`-`0116`, Deno **30 tests** green, web release + debug
  APK built, `build/web-public` rebuilt and republished. Live inert smoke:
  `public_pass_renewal` unknown token -> `null`, `pass-renewal-intent` ->
  `503 PaymentsNotConfiguredError`, `queue_pass_renewal_reminders()` -> 0 with
  the flags off.
- Not verified: a real sandbox renewal payment (no Wompi/Meta credentials) and
  the approved template (waiting on Meta). Task 7.2 of the change records this.

## Online payments (2026-11-17, `0112`-`0114`)

- Invariant: `amount_charged = online_paid_amount + desk_due` (`desk_due >= 0`).
  Reports derive the desk part as `amount_charged - online_paid_amount`; never
  store the split twice.
- `online` is a **server-only** payment method. `check_out` keeps rejecting it
  from the caller (`InvalidPaymentMethod`) and sets it when `paid > 0 and
  desk_due = 0` (after the pass override). The Flutter enum still has no online
  member on purpose: `PaymentMethod.values` drives the dialog buttons.
- `online_settlement_amounts(gross, paid, paid_at, exit, grace)` is the single
  rule: inside the window the charge is exactly `paid` (desk due 0); outside it
  `greatest(gross, paid)` and the desk collects the difference. `check_out`,
  `check_out_preview`, `public_session_summary` and `session_settlement` all
  call it; do not re-implement the comparison.
- Three switches must agree to protect a lot: Wompi secrets in `.env` (restart
  `functions`), `PAYMENT_REDIRECT_BASE_URL`, and the lot switch in Ajustes.
  Turn the lot switch on **last**; on without keys refuses online payment and
  the page sends the customer to the desk.
- The webhook is the only source of truth: `payment-webhook` verifies the
  SHA-256 checksum over the raw body and calls `apply_payment_event` (service
  role). It MUST stay reachable without a JWT, so `FUNCTIONS_VERIFY_JWT` stays
  false. The redirect page only polls `payment_intent_status(reference,
  plate)`, which returns `null` for a wrong plate (no oracle).
- `payment_events` (`unique (gateway, transaction_id, gateway_status)`) is the
  dedupe; an `APPROVED` event for an `expired` intent still pays (money was
  taken), an approval for a closed session records `late_closed` and notifies
  the admins, and a `VOIDED` subtracts the amount while the session is open.
  Refunds are human decisions, never automatic.
- `settle_payment_intent` is the only dispatch on `payment_intents.kind`
  (`add-pass-auto-renewal` re-declares it to add `pass`); the hook functions
  (`fare_pricing_step`, `fare_reward_step`) do not exist yet and belong to
  `add-merchant-validations`/`add-dynamic-pricing`.
- Client: `features/online_payments` (cubit polls every 3 s, stops at a final
  status or 180 s). `/evidence` wraps `EvidenceCubit` + `OnlinePaymentCubit`
  and forwards `?pay=`; the panel hides when the switch is off, the session is
  closed or `amount_due` is 0.
- Gotcha: `functions.invoke` turns a dropped connection into
  `FunctionException(status: 0)`; the data source maps that to `NetworkFailure`
  and any `{"message": "<Name>Error"}` body to `ValidationFailure(name, name)`
  for every status (429/503 included), otherwise the code is lost.
- Gotcha: a polling test must not `pumpAndSettle` (each poll emits a state and
  schedules a frame forever). Use `pump()` twice and let the teardown close the
  cubit; `await cubit.close()` while its widget is still mounted deadlocks.
- Gotcha: `fake_async` is now a declared dev dependency (the waitlist test
  imported it transitively and the analyzer complained).
- Jobs: `jobs.sh`/`notifications-cron.sh` run `expire_payment_intents` and
  `dispatch /functions/v1/payments-reconcile`. The reconcile job uses the same
  `apply_payment_event`, so a lost webhook is recovered, and it is inert
  (`{configured:false}`) without keys.
- Edge Functions live in `payment-intent`, `payment-webhook`,
  `payments-reconcile` with tests next to `_shared/*_test.ts` (Deno tests must
  not live inside the function folders: `supabase/.gitignore` only allowlists
  `index.ts` there).
- ASSUMPTIONS to confirm with Wompi before go-live: the event JSON shape and
  checksum concatenation, the checkout integrity signature, the minimum amount
  per method, `GET {api}/transactions?reference=` for the reconcile, and one
  merchant account per deployment.
- Gatekeeper (2026-11-17): migrations `0112`-`0114` applied live (defaults
  `online_payments_enabled = false`, grace 15, minimum 1500), **1493 tests**
  green, coverage 80.0% global (application 91.8%, domain 60.8%,
  infrastructure 45.0%), `flutter analyze` clean, SQL suite green over
  `0001`-`0114`, Deno **22 tests** green, web release + debug APK built,
  `build/web-public` rebuilt with the LAN API and `APP_URL` and republished
  (`/evidence` 200). Live inert-path smoke: `payment-intent` →
  `503 PaymentsNotConfiguredError`, anon `payment_intent_status` → `null`,
  `online_settlement_amounts(9000, 6000, now, now, 15)` → charged 6000 /
  desk_due 0. No device attached: the APK was not installed.
- Not verified: a real Wompi sandbox payment (no credentials), the function
  inside the edge-runtime container (Deno tests use mocks), and the operator
  smoke (task 6.2 of the change). The SQL suite runs the schema, RPCs and
  check-out blocks.

## Customer feedback (2026-11-17, `0111`)

- `session_feedback` (lot, session unique, rating 1..5, comment <= 500,
  created_at) is read-only for clients (select grant + `lot_id =
  current_lot_id()` policy); inserts happen only inside
  `public_submit_feedback` (security definer), which derives the lot from the
  session, never from the request.
- The key is the session **plus** the plate (uppercase, blanks removed), same
  as `/evidence`: the id alone walks integers and the plate alone is guessable.
  `public_feedback_session` returns `null` for an unknown session or a wrong
  plate — "not found" is an answer, not an error.
- Only closed sessions are rateable (`exit_time is not null`); `unique
  (session_id)` plus `on conflict do nothing` is what makes a double tap safe
  (`FeedbackAlreadyError`). Do not replace it with a pre-check: the conflict
  path is the dedupe.
- `feedback_summary(p_days)` is platform-admin only (`require_admin()`, like the
  reports) and lot-scoped; `average_x10` (43 = 4.3) and `response_rate_bp` are
  integers so Dart never averages floats. `closed_sessions` counts exits in the
  period in the business timezone; `recent` is the newest 20 by
  `(created_at desc, id desc)`.
- Flutter: `features/feedback` (public survey cubit + admin summary cubit);
  `/feedback` is public in `authRedirect`, `/satisfaction` is a deferred admin
  route and a management destination (home shortcuts and sidebar derive from
  it). The period chips keep the content
  (`FeedbackSummaryLoaded.refreshing`) instead of flashing the skeleton.
- Receipts: `ReceiptData.feedbackUrl` (built by
  `core/receipt/feedback_link.dart` from `APP_URL`) drives the QR in the
  PDF/thermal/on-screen receipt and the line in the manual WhatsApp message;
  without `APP_URL` nothing is printed. `ReceiptLabels.feedbackHint` is ASCII
  for the thermal printer.
- Online only on purpose: nothing is queued in the outbox; a failed submit
  keeps the stars/comment in the page and shows the localized retry.
- Live smoke (2026-11-17): anon lookup with `mjs 368` resolved session 55, anon
  submit stored "Prueba de humo" (rating 5), admin `feedback_summary(30)`
  returned `average_x10 50`, `response_rate_bp 667` (1/15 exits) and the
  five-bucket distribution; the smoke row was deleted afterwards.
  Test count: 1437; schema `0001..0111`.

## Live deployment (2026-11-05)

- Web dev + public host `http://192.168.0.17:8080`, API `:8017`, APK installed
  and open on `192.168.0.2:34591` (the wireless serial changes on reconnect;
  read it from `adb devices`). Login `admin` / `123456`.
- Lot 1 has `police_phone` empty on purpose: the emergency panel falls back to
  **123** until the quadrant is configured in Ajustes → Emergencias.
- Live smoke against PostgREST passed: `vehicles.owner_name` is selectable,
  `update_vehicle_flags`/`vehicle_history` return `owner_name`, and
  `parking_settings.police_phone` can be PATCHed and cleared. The smoke left
  the column empty.
- Screenshots work with `adb exec-out screencap -p` while the phone is
  unlocked; a black PNG means the screen was locked. Verified the red
  emergency appbar button and the emergency panel this way.

## Owner preferences (durable)

- The owner writes in **Spanish** and expects Spanish replies; code, comments,
  tests, docs and OpenSpec artifacts stay **English** (see `AGENTS.md`).
- Visual work is iterative: they ask for "más bonito" and expect the shared
  design system (tokens, `MetricCard`, `SectionHeader`, `FilterBar`, empty/error
  states) to be used, never one-off styling. Keep `docs/ui-kit.md` truthful.
- Every batch: `flutter test` + `flutter analyze` + SQL suite, rebuild web and
  APK, restart the Chrome dev app, commit and push (never leave it unpushed).
  Report the phone/adb state honestly when the device is offline.

## What shipped recently

1. High priority: pass charges/payments, backup/restore scripts, real SQL CI.
2. Medium: pass-charge backfill (`0017`), audited shift corrections (`0018`),
   offline guards for cash/shift/pass collection, notification deep links,
   admin PIN reset/delete with last-admin/self-delete guards.
3. Low/product: lost ticket full daily tariff (`0019`), vehicle notes +
   admin-only blacklist (`0020`), capacity reservations and full-category
   pre-blocking (`0021`), localized printed receipts (`ReceiptLabels`),
   skeletons honoring reduce-motion, browser push (VAPID + service worker,
   `0022`).
4. Multi-lot: `0023` (lots, members, `lot_id` columns, unique keys),
   `0024` (`current_lot_id`, lot CRUD, re-scoped policies/RPCs/reports,
   `report_revenue_all`), `0025` (offline replay lot capture via
   `resolve_lot`), `0026` (`list_lot_members`).

## Emergency action (2026-11-05)

- `parking_settings.police_phone` (`0079`, 3..15 digits or empty) is edited in
  **Ajustes → Emergencias**. `EmergencyAction` sits in every app bar
  (`ListPageScaffold` covers the admin lists) and in the sidebar footer; the
  phone drawer has a highlighted `EmergencyDrawerTile`.
- The panel shows the site name/address (to report), the quadrant number and a
  56 dp call button. Empty setting falls back to **123**; admins see
  "Configurar en Ajustes", operators a note to ask the admin.
- `test/features/emergency/presentation/emergency_dialog_test.dart` covers the
  configured number, the 123 fallback and the settings shortcut; the settings,
  shell, SQL and repository tests cover the rest. Test count: 993, schema
  `0001..0079`.

## Home weekly trend (2026-11-06)

- `0080_dashboard_trend` adds `dashboard_trend(p_days default 7, allowed
  1..31)`: `security definer`, `require_app_user()`, lot-scoped through
  `current_lot_id()`, business timezone. It returns
  `{lot_id, start_date, end_date, days:[{date, revenue, entries, exits}]}` and
  uses `generate_series`, so quiet days are zero rows (the client never fills
  gaps). Operators may call it (unlike `report_revenue`); an out-of-range
  `p_days` raises `InvalidTrendRangeError`.
- `CheckOutRepository.dashboardTrend()` feeds `DashboardLoaded.trend`; a failed
  trend degrades to `DashboardTrend.empty` without hiding the rest of the home
  (same rule as `todaySummary`). `TrendCard` in
  `home/presentation/widgets/dashboard_widgets.dart` paints the bars scaled to
  the peak day (today in `tertiary`), the weekly revenue/entries/exits totals,
  a skeleton while loading and a quiet-week message; admins get a reports
  shortcut, operators do not.
- Tests: entity parsing, cubit degradation, card totals/quiet/failure and the
  admin-only shortcut; SQL covers the contiguous 7-day series, today's revenue,
  invalid ranges and lot isolation. Test count: 1013; schema `0001..0080`.
- The new 400 px + 1.6 text-scale test exposed a pre-existing overflow in
  `_CapacityRow` (home capacity card): its label is now clamped to two lines
  and the counter is a flexible, ellipsized `Text`. Keep the test; it guards
  both cards.

### Home trend comparison + parallel load (2026-11-09)

- The dashboard asks for `dashboard_trend(days: 14)`. `TrendCard` paints the
  last 7 (`window(7)`) and compares them with `window(7, skip: 7)`: success
  chip when revenue grows, warning when it drops, neutral "same as last week"
  when flat, and no chip when the previous window is incomplete or earned
  nothing (a zero base would divide by zero).
- `DashboardCubit._fetch` awaits occupancy first, then runs today / trend /
  capacity / board / inside with the record `.wait` (concurrent, each with its
  own `catchError`). `FakeCheckOutRepository.todayGate` + `pumpEventQueue`
  prove the extras start before the gated one finishes.
- The KPI grid shows `SkeletonPulse` + four `SkeletonCard`s while the first
  load is in flight. `SkeletonPulse`/`SkeletonCard` are public in
  `core/widgets/skeleton.dart` (`SkeletonCardList` reuses them).
- Gotcha: never `pumpAndSettle` while the dashboard is still loading — the
  skeleton pulse repeats forever. Use `pump()` and complete the gate first.

### Bay maintenance history (2026-11-09)

- `0081` adds `parking_spot_events` (lot, spot, spot_code, status, reason,
  actor, created_at; RLS `lot_id = current_lot_id()`, select grant only). The
  RPC `save_parking_spot` gained a trailing `p_reason text default null` and
  logs a row on real status transitions (a bay created already out of service,
  or an update that changes the status). A no-op save does not pollute it.
- The 6-argument `save_parking_spot` overload is **dropped on purpose**: with
  the trailing default, keeping both makes 6-argument calls ambiguous (same
  trap as `check_in`). Positional test calls still work.
- `list_spot_events(p_spot_id, p_limit default 20)` returns newest first and
  must order by `created_at desc, id desc`: `now()` is constant inside a
  transaction, so the id is the tiebreaker between two transitions made in the
  same RPC/test.
- UI: turning a bay off reveals an optional reason (3..200 characters or
  empty; shorter values are blocked client-side), "Ver historial" opens a
  dialog with skeleton/empty/error+retry, and the editor refreshes
  `DashboardCubit` whenever the map changes so the home board is not stale.
  Operators can read the history; only admins can change a bay.
- Live smoke (PostgREST): took bay S1 out with "prueba de humo", the event came
  back with actor Admin and the reason, then restored it and deleted the two
  smoke rows. Test count: 1022; schema `0001..0081`.

### Offline dashboard cache (2026-11-09)

- `DashboardSnapshot` (`home/domain/entities`) serializes occupancy, today,
  trend and capacity + `cachedAt` as versioned JSON. `DashboardCache` is the
  port; `HiveDashboardCache` stores it in the `cache` box under
  `dashboard_<lot>` so switching sites never shows another site's numbers.
  `HiveKeyValueStore.init()` opens `cache` for the same cold-start reason as
  `preferences` (`get` is synchronous and only sees open boxes).
- `DashboardCubit` writes the cache only after a **complete** load (occupancy
  plus today/trend/capacity all succeeded); a degraded load never overwrites a
  good snapshot. On a failed initial/lot-switch load it reads the cache and
  emits `DashboardLoaded(cachedAt: ...)` (`isStale`); without a cache it still
  emits `DashboardFailure`. Cache read/write errors are ignored.
- The stale state carries only the KPIs: the space board and inside list stay
  empty and `HomePage` hides them (including the wide side panel), showing
  `_StaleDashboardNotice` above the summary with the capture time and a retry.
  The shell `OfflineBanner` still reports connectivity separately.
- Coverage floors raised with the new domain tests: global 79 (79.2 measured),
  application 90 (90.7), domain 52 (53.3), infrastructure 40 (40.3).
  Test count: 1030; schema `0001..0081`.

### Hourly traffic reports (2026-11-09)

- `0082_report_hourly_traffic.sql`: `report_hourly_traffic(date, date)` is
  admin-only (`require_admin()`), lot-scoped, and returns
  `{start_date, end_date, timezone, hours:[{hour, entries, exits}]}` for all
  24 business-day hours (quiet hours included). Entries count `entry_time`;
  exits count closed `exit_time`; the 0069 lot/entry and lot/exit indexes cover
  both.
- `HourlyTraffic`/`HourlyTrafficPoint` sort the buckets; `ReportsCubit` loads
  it in the same `Future.wait` as the other reports and **degrades to empty**
  when the RPC fails, so the page never fails because of the chart.
  `HourlyTrafficChart` is a 4/6/8-column grid scaled to the peak entry hour,
  with a peak-hour summary, per-cell tooltip/semantics (entries + exits), an
  empty state and a legend.
- The new 400 px test exposed a pre-existing overflow in `_DeltaRow` ("vs
  previous period"): it now uses a `Wrap`, so it flows to a second line instead
  of overflowing the summary card.
- Coverage: global 79 (79.3), application 90 (90.7), domain 53 (54.2),
  infrastructure 40 (40.2). Test count: 1036; schema `0001..0082`.
- Live smoke: `report_hourly_traffic(2026-11-03, 2026-11-09)` returned 24
  buckets with the expected entries/exits and `America/Bogota`.
- Follow-up: the report presets added **Este mes / Mes anterior** (calendar
  boundaries) and moved from a `SegmentedButton` to `ChoiceChip`s inside the
  `FilterBar`, so they wrap on phones. `reportCsv` gains
  `hourly_entries`/`hourly_exits` raw rows and `buildRevenueReportPdf` a
  "Tráfico por hora" table via `reportHourlyRows`; both include only hours
  with movement. Test count: 1039.

### Audit search (2026-11-09)

- `0083_audit_search.sql` drops/recreates `list_audit_log` with a trailing
  `p_search text default null` (the 5-arg overload must stay dropped: with the
  default, leaving both makes 5-arg calls ambiguous). It also fixes a real bug:
  the old version limited the newest N rows **before** filtering by actor, so
  selecting an actor only searched that page. Filters now run in the scan and
  the limit applies last.
- Search is case-insensitive over `entity_id`, `table_name`, actor
  username/display name, and `after`/`before` `plate`/`name`; an empty term
  means no filter and it composes with table/actor/date. JSONB text is not
  searched wholesale (avoids matching timestamps/keys by accident).
- Flutter: `AuditLoaded.search` + `AuditCubit.load(search:)`; the page adds a
  300 ms debounced `SearchField`, clears it with "Limpiar filtros", and the PDF
  subtitle includes the term. Tests cover search persistence, clearing and the
  debounced reload. Test count: 1041; schema `0001..0083`.
- Live smoke: `list_audit_log` with `p_search=LCR481` returned the vehicle row
  (`entity_id 34`).

### In-app evidence viewer (2026-11-09)

- `0084_vehicle_history_evidence.sql` redefines `vehicle_history` with a
  per-session `photo_count`, scoped to `current_lot_id()`: the history lists
  sessions from every site, but evidence viewing (and its count) follows the
  active lot, matching the evidence RLS policy.
- `SessionEvidenceRepository` lists `evidence_photos` and signs each object for
  one hour. A refused signature keeps the row with `url = null` (the tile shows
  a cloud-off placeholder instead of hiding that evidence exists); list errors
  map to a `Failure` and the sheet offers retry.
- The history tile shows "Ver evidencias (N)" when `photo_count > 0`, below the
  amount so the action row never overflows a 360 dp phone. The bottom sheet has
  a photo grid (tap → black `InteractiveViewer` dialog) and video tiles (tap →
  external player), with skeleton/empty/error states.
- Tests: SQL photo_count, entity parsing, remote signing/denied/list-failure
  with a MockClient, repository delegation, sheet states and the history
  action. Test count: 1051; schema `0001..0084`.
- Follow-up: the check-out row also shows an "Evidencias (N)" `ActionChip`
  when the session has photos, using the same sheet (`CheckOutPage`'s
  `evidenceRepository` is the test seam). It wraps with the status chips, so
  the 400 px row stays overflow-free. Test count: 1052.
- Live smoke: `vehicle_history('LCR481')` returned session 48 with
  `photo_count: 2` (session 43 has 0).

### Site setup checklist (2026-11-09)

- `0085_lot_setup_status.sql` adds `lot_setup_status()` (any lot member):
  category count, active tariffs, car/moto capacity, active bays and
  address/phone flags. `complete` requires categories, tariffs and
  capacity-or-bays plus address and phone. It is `security definer` and reads
  `current_lot_id()`.
- `CheckOutRepository.lotSetup()` feeds `DashboardLoaded.setup` (unknown on
  failure, never a false "unconfigured"). `SetupChecklistCard` on the home is
  admin-only, hidden when complete/unknown, and shows 4 steps with a progress
  bar and links (`/categories`, `/tariffs`, `/settings`). Operators never see
  it; the card is the onboarding fix for the "new lot without categories"
  gotcha.
- Tests: SQL flags against `parking_settings` and an incomplete lot, entity
  step math, cubit fallback to unknown, and home visibility for admin/
  operator/complete. Coverage floor: domain 54 (55.0 measured). Test count:
  1058; schema `0001..0085`.
- Live smoke: `lot_setup_status()` for lot 1 returned
  `complete: true` (5 categories, 7 active tariffs, capacity 20/10,
  address/phone set).

### Evidence from records (2026-11-09)

- `0086_session_records_evidence.sql` recreates `session_records` with a
  `photo_count` per row (the query is already lot-scoped, so no extra filter is
  needed). The activity log shows "Evidencias (N)" under the times when the
  count is positive and opens the shared evidence sheet; the log row still
  opens the vehicle history when tapped elsewhere.
- `SessionRecord.photoCount` + `RecordsPage(evidenceRepository:)` (test seam).
  Tests cover the SQL count, the parser and the log action; no evidence is
  queried until the operator taps the action. Test count: 1059; schema
  `0001..0086`.
- Live smoke: `session_records` for `LCR481` returned session 48 with
  `photo_count: 2` (session 43 with 0), matching `vehicle_history`.

### Revenue chart in the PDF (2026-11-09)

- `buildRevenueReportPdf` now draws a compact bar chart above the by-day table:
  `revenueBarHeights` (pure, tested) scales the best day to 68 pt and zero days
  to 0; `buildRevenueBarChart` renders it with the first/last dates underneath
  and no per-bar labels (the table below keeps the exact numbers). An empty
  range skips the chart, and quiet periods keep flat bars.
- No new SQL. Test count: 1061; schema `0001..0086`.

### Parallel page loads (2026-11-09)

- `ShiftCubit.load` runs `current()` and the admin `history()` in one
  `Future.wait`; `ReservationsCubit.load` runs active reservations and
  categories together; `MonthlyPassesCubit.load` starts passes, pending
  payments, vehicles and tariffs together (`Future.wait<Object>` + casts,
  still wrapped in the `on Failure` handler so list failures keep their
  screen-level state). Each page saves one or more sequential round trips.
- Tests use gates on the first fake call (`currentGate`, `activeGate`,
  `listGate`) and `pumpEventQueue` to assert the second call already started.
  Test count: 1064; schema `0001..0086`.

### Hourly chart in the PDF (2026-11-09)

- The hourly section of the revenue PDF now draws 24 bars (`buildHourlyBarChart`)
  scaled to the busiest entry hour, with 00/06/12/18/23 labels; the table below
  keeps exact entries/exits. `hourlyBarHeights` is pure and tested (busiest =
  68 pt, zero hours = 0). No new SQL. Test count: 1066.

### Startup splash (2026-11-09)

- `main()` now `runApp`s a minimal `_BootstrapSplash` (logo + loading, theme
  and locale from the cubits) **before** `await authCubit.restore()`. The real
  `ParkingApp` replaces it once the restore (Hive session + lot memberships +
  `x-lot-id`) resolves, so a slow network no longer leaves a blank screen.
  `initialLocation` stays `homePath`, so deep links/bookmarks are unaffected.
- `AuthCubit.restore` catches local-storage errors and emits
  `AuthUnauthenticated` (a corrupt cache lands on login, never a stuck splash).
  `SyncService.start()` still runs after the restore so queued writes never
  fire token-less.
- `SplashPage` test covers the brand + progress; test count: 1067.

### Check-in first paint (2026-11-09)

- Known-plate suggestions no longer download `listPage(limit: 200)` on open:
  `_loadKnownPlates` starts on the second typed character, guards against
  concurrent loads, and marks a failed attempt as done so typing does not
  hammer a failing endpoint (a successful check-in still refreshes it).
- When the shell already has a `DashboardLoaded` state, the check-in page
  refreshes only the space snapshot (`DashboardCubit.refreshCapacity`, one
  request) instead of `load()` (occupancy + today + trend + capacity + board +
  inside + setup). A successful entry still does the full refresh so the home
  counters stay fresh.
- Tests: `vehicle.listPageCalls` stays 0 for one letter and becomes 1 on the
  second; a preloaded dashboard does one occupancy read and one extra capacity
  read on open (`occupancyCalls == 1`, `capacityCalls == 2`). Test count: 1069.

### PDF fonts and the em dash (2026-11-09)

- The `pdf` package uses built-in Helvetica, which has **no em/en dash
  glyphs**: the report and records PDFs were drawing a missing glyph for
  `—`. PDF date ranges now go through `Formatters.pdfDateRange` (ASCII
  hyphen) and the shift/records separators use the same ASCII hyphen. The
  middle dot `·` and Spanish accents are fine (Latin-1).
- On-screen labels may keep the typographic dash; only PDF text must stay
  ASCII/Latin-1. A test guards `pdfDateRange` against `—`/`–`, and the PDF
  suite no longer logs "Unable to find a font to draw". Test count: 1070.

### Vehicle search by owner (2026-11-09)

- `VehicleRepository.listPage(plate:)` became `query:` (interface, remote,
  repository, fakes): the remote builds
  `vehicleSearchFilter(query)` → `plate.ilike."%term%",owner_name.ilike...,
  owner_phone.ilike...` (values quoted so names with spaces/commas do not break
  the PostgREST `or` expression). Empty/blank → no filter.
- The offline cache filter mirrors plate/owner-name/owner-phone; the page label
  is "Buscar placa o propietario" with a "Placa, nombre o teléfono" hint.
  No schema/RLS change: owner data already exists and vehicles are global.
- Tests: filter builder (including quote safety), cubit search by name and
  phone, plus the existing paging/offline tests. Live PostgREST check: the
  quoted `or` filter found `LCR481` by plate, by "Samuel" (owner name) and by
  "310428" (owner phone). Test count: 1074.
- Follow-up: monthly passes apply the same owner search client-side
  (`MonthlyPassesLoaded.matchesPass/matchesPayment` over plate, owner name and
  phone; pending charges resolve the owner through the loaded vehicles). The
  page label/hint say "Buscar placa o propietario". Test count: 1075.
- Follow-up: each registry row has a "Ver historial" action → `/history?plate=…`
  (`VehiclesPage(onHistory:)` is the test seam); the row still fits 400 px with
  three actions. l10n gotcha: `vehicleHistoryOpen` was already the "in progress"
  label, so the action key is `vehicleHistoryAction` (a duplicate key silently
  wins in gen-l10n). Test count: 1077.
- Follow-up: a vehicle with no open session offers "Registrar entrada" from
  its history (`/check-in?plate=`, `onCheckIn` injectable); a vehicle already
  inside keeps the charge action. Fixing the sample fixture's `openSessions`
  exposed the guard in tests. Test count: 1153.

### Public booking page (2026-11-09)

- `0087_public_booking.sql` adds `customer_name`, `customer_phone` and
  `source` (`app`/`public`) to `category_reservations`, a shared
  `reservation_capacity_check(lot, category, plate)` (same locks/order as
  check-in; `create_reservation` now delegates to it), anon
  `public_availability(lot)` (identity + per-category availability, **no
  plates**) and anon `public_create_reservation(...)` with guards: 10 min..24 h
  window, one active hold per plate/lot, two active public holds per phone,
  plate/phone validation and the full category/group refusal. Anon has no
  SELECT grant on the reservation table. Public holds carry the customer
  name/phone and `source='public'`.
- Flutter `features/public_booking`: entities/cubit/repository + a mobile-first
  page at `/reserve?lot=<id>` (public in `authRedirect`). Hero with lot
  identity/logo/contact, live category cards (available/full/no limit, progress
  bar), plate/phone/name + hourly duration chips, submit, and a confirmation
  with code, until, call/WhatsApp and "Hacer otra reserva". Loading skeleton,
  empty, error+retry and inline submit errors. Linked from the public policy
  page and the evidence page; DI registers the repository/cubit.
- Live smoke: `public_availability(1)` returned the lot and categories; anon
  `public_create_reservation` created `WEBTEST1` (`source=public`, phone
  stored), then the row was deleted. A full booking through the deployed page
  (headless Chrome, 420 px) created reservation #2 and rendered the
  confirmation; the row was deleted afterwards.
- **Deep links were broken on web** (found while testing the page on the
  phone): the bootstrap splash's `MaterialApp` pushes its own route to the
  browser history, so by the time the router was built the engine reported `/`
  and `/reserve`, `/policies` and `/evidence` all redirected to `/login`.
  Fix: `initialRouteFrom(Uri.base)` (pure, unit-tested) is captured in
  `main()` **before** the first `runApp` and passed to `buildRouter` through
  `ParkingApp.initialLocation`; mobile keeps home. Do not move that capture
  after `runApp` — the history is already rewritten by then.
- Abuse note: there is no captcha/proof-of-work; the per-plate/phone limits and
  capacity guard are the only controls. Add a captcha at the edge if the page
  is exposed to the open internet.
- `0088_public_booking_contact.sql` makes the name required and the phone a
  Colombian mobile (10 digits starting with 3, optional +57, stored as the
  10-digit local form so the per-phone guard still counts one customer). The
  check is duplicated in a table constraint (`source = 'public'` rows need
  name + `^3[0-9]{9}$`), so a direct insert cannot bypass it. The Flutter rule
  lives in `features/public_booking/domain/phone_rules.dart`
  (`normalizeMobilePhone`, shared by the form validator and the submit).
- `0089_public_booking_notification.sql`: a public hold inserts a
  `public_reservation` notification for the lot's active admins (dedupe
  `public_reservation:<id>:user:<uid>`), body with the customer, category and
  expiry in the lot timezone. Flutter maps the type to "Reserva web" with an
  event icon and routes the tap to `/reservations`; it is also in the inbox
  filter.
- The reservations board shows `customer_name`/`customer_phone`/`source` (a
  "Web" badge) with call/WhatsApp actions, and its search matches plate, name
  or phone. `openDialer` lives in `core/utils/dialer.dart`.
- **Operators now run the board** (decision taken 2026-11-09): `/reservations`
  is in `operatorRoutes`, the home "Ver reservas" shortcut is not admin-only,
  and the management section on Home lists only the sections the role may use.
  `0090` widens the `public_reservation` alert to every active lot member
  (admins + operators); the SQL test checks one row per active member and none
  duplicated. If this is ever reversed, restore the allowlist entry, the home
  guard and the audience in the RPC together.
- `0091_public_cancel_reservation.sql`: the customer cancels with code +
  plate + phone (anon); only `source = 'public'` and `status = 'active'` rows
  are updated, anything else raises `ReservationNotFoundError`. The page keeps
  the plate/phone in the cubit after submitting so the confirmation can cancel
  without asking again, and shows a "Reserva cancelada" screen. Cancelling is
  only reachable from the confirmation screen today — a "cancel with my code"
  lookup is the natural follow-up.
- `0092_public_reservation_lookup.sql`: code + mobile returns the active
  public hold (`null` when nothing matches, so "no encontramos" is an answer
  and not an error), used by the "¿Ya reservaste?" card at the bottom of
  `/reserve`. The card reuses the same RPC for the plate, so cancelling from
  the lookup still sends code + plate + phone.
- `0093_public_availability_prices.sql`: `public_availability` per-category
  `hourly_amount` from `tariffs` (`type='hourly'`, active, first row; `0` when
  unset). The card shows `Money.formatAs(currency, amount)` and falls back to
  "Tarifa en recepción" for `0`, so a missing tariff never looks free.
- Public page polish: "Cómo llegar" (`core/utils/maps_launcher.dart`,
  `mapsUrl` is pure and tested) opens a Google Maps search for the lot address;
  `PublicBookingPage.refreshInterval` (1 min, `null` disables it in tests) calls
  `PublicBookingCubit.refresh`, which re-reads availability without emitting
  the loading state, so the form never flashes.
- The reservations board has a "Solo web" filter (`isPublic`) beside "por
  vencer"; `_clear` resets both.
- **Scheduled jobs**: `supabase-jobs` (docker-compose) runs
  `supabase/jobs.sh` every `JOBS_INTERVAL_SECONDS` (default 300) inside the
  network: monthly-pass/overstay alerts, renewals, `expire_reservations`,
  purges and the push/WhatsApp dispatch via busybox `wget` to
  `http://api-gw:8000`. Why: the stock image has no pg_cron and this host has
  no `crontab`, so nothing expired holds or dispatched push. Verified by
  inserting an active hold that ended 30 h ago and restarting the service: it
  became `expired` within seconds, and `push-dispatch` answered
  `{"configured":false}`. `supabase/notifications-cron.sh` still works from
  host cron; both are idempotent.
- The reservations board shows `#<id> · Hasta …` on every card and its search
  matches a 1..6 digit code exactly (`_matches`), so the customer's "code #7"
  is usable at reception; check-in is still the one-tap action on the card.
- `0094_reservation_grace.sql`: `reservation_grace()` = 15 min, used by the
  shared capacity check, `public_availability` and `check_in` (which now marks
  a late hold `used`). Dart mirrors it as `Reservation.graceWindow`, the board
  queries `reserved_until > now - grace` and flags those cards "En tolerancia".
  If the window changes, update the SQL function and the Dart constant together.
- `0095_public_booking_whatsapp.sql`: `public_create_reservation` queues a
  `reservation_confirmed` row (params: name, plate, "DD/MM HH24:MI", lot) when
  `whatsapp_auto` is on; the Edge Function maps the template with
  `WHATSAPP_TEMPLATE_RESERVATION` (default `reservation_confirmed`). Live
  smoke: reservation `WAMSG1` queued
  `["Ana Wa","WAMSG1","10/11 10:40","Parqueadero"]`; row removed afterwards.
  Reminder: the live lot has `whatsapp_auto = true`, so every new web booking
  queues a message — approval of the Meta template is what makes it send.
- `0096_whatsapp_purge_pending.sql`: the purge drops rows older than 90 days
  regardless of status, so a queue that cannot drain does not grow.
- `/reserve` when everything is full: `availability.hasAvailability` false
  renders `_NoSpace` (message + phone/WhatsApp) instead of `_FormCard`; the
  lookup card stays and the 1-minute refresh restores the form by itself.
- Test count: 1153; schema `0001..0096`.

### Public booking bot protection (2026-11-10)

- `0103_public_booking_protection.sql`: the booking body lives in
  `public_create_reservation_verified` (**service_role only**; the revoke
  names `anon, authenticated` because Supabase default privileges grant new
  functions to them). `public_create_reservation` keeps its 6-arg signature
  and anon grant as a gate: `CaptchaRequiredError` when
  `parking_settings.public_booking_captcha` is on, else it calls the verified
  body. No parameter was added on purpose (no overload). When the booking
  rules change, edit the **verified** function, not the gate.
- Throttle: `public_booking_hourly_limit` (1..1000, default 20) = public holds
  created per lot in the last hour, any status, counted under
  `pg_advisory_xact_lock(hashtext('public_booking_throttle'), lot)` taken
  before the capacity locks. `source = 'app'` holds are outside it.
  `BookingThrottledError`.
- `set_public_booking_protection(p_captcha, p_hourly_limit)` (lot admin, null
  keeps the value). There is no UI for it yet.
- Edge Function `public-booking`: verifies Turnstile with
  `TURNSTILE_SECRET_KEY`, then calls the verified RPC with the service key.
  No secret → forwards to the anonymous RPC with the anon key (inert, never
  permissive). Errors travel as `{"message": "<Name>Error"}`
  (`CaptchaRequiredError`/`CaptchaExpiredError`/`CaptchaFailedError`/
  `CaptchaUnavailableError`, throttle as 429). `TURNSTILE_VERIFY_URL` exists
  only to point it at a mock.
- Three switches must agree to protect a lot: secret in `.env` (+ restart
  `functions`), `--dart-define=TURNSTILE_SITE_KEY` in the web build, and the
  lot switch. Turn the lot switch on last; on without keys = online booking
  refused for that lot.
- Flutter: the client picks the path by the token — no token → RPC (today's
  request), token → `functions.invoke('public-booking')`. The page takes
  `captchaSiteKey` + an injectable `captchaBuilder`; `presentation/captcha/`
  has the Turnstile web view behind a conditional export (stub elsewhere, so
  mobile shows no widget). Tokens are single use: the page drops the token and
  re-renders the challenge after every submit.
- Gotcha: a new Edge Function must be allowlisted in `supabase/.gitignore`
  (`volumes/functions/**` is ignored) and any new function env var must be
  added to the `functions` service in `supabase/docker-compose.yml`.
  `public-evidence`, `whatsapp-dispatch` and `evidence-archive` are **not**
  allowlisted (untracked), and `WHATSAPP_*`/`VAPID_*` are not passed to the
  container — both predate this change and are still open.
- Gotcha: `supabase/tests/run.sh` fails at "anon read the reservation table"
  on the image's pre-initialized database (`POSTGRES_DB`, where Supabase
  default privileges give anon table access) — also at `17b454e`, before this
  change. It passes on a plain `create database` scratch database, which is
  what the documented command uses.
- Not verified: the real Turnstile iframe in a browser and the function inside
  the edge-runtime container (it was exercised with Deno against mocks).
- Test count: 1172; schema `0001..0103`.

## Cash anomalies (2026-11-12, `0110`)

- Eight rules, one row per finding, dedupe key chosen so a legitimate
  recurrence is new and a review is final: `shift_shortage:<operator>:<max id>`,
  `lost_ticket_rate:<operator>:<ISO week>`, `post_close_adjustment:<adj id>`,
  `zero_charge:<session id>`, `short_lost_ticket:<session id>`,
  `discount_rate:<admin>:<ISO week>`, `shift_open_long:<shift id>`,
  `session_open_long:<session id>`. A dismissed row stays in the table, so it is
  never raised again (the job inserts `on conflict do nothing`).
- Thresholds live in `anomaly_settings`, **not** `parking_settings`: every lot
  member can read the latter, which would tell operators exactly how much they
  can get away with. The table policy requires `is_lot_admin(lot_id)` and the
  active lot; operators get 0 rows and `AdminRequiredError` from the RPCs.
- `detect_cash_anomalies()` runs under `pg_try_advisory_xact_lock`, so the host
  cron and the jobs container overlapping is a no-op, and notifies once per lot
  and run: the "not yet notified" state is the `notified_at` column, not job
  memory. Low-severity findings never notify.
- Findings explained by later changes: `anomaly_zero_charge_excluded(session)`
  returns false today; `add-merchant-validations` (and a future loyalty change)
  redefine it with `create or replace` to return true for an explained zero.
  Nothing else has to change when they land.
- Attribution gap: the closing operator is `parking_sessions.shift_id ->
  shifts.operator_id`; a session closed without an open shift is invisible to
  the per-operator rules (it still feeds the session-based ones). Adjustments
  and discounts are reported to admins about admins: the audit log is the second
  line of review, there is no role above lot admin.
- `exempt` is a zero charge any operator can pick, so it is flagged `medium`
  (not high); a monthly pass is excluded. A shift with `difference is null` is
  ignored (it is open).
- Jobs: `run detect_cash_anomalies` and `run purge_cash_anomalies` in
  `jobs.sh` (and the equivalent psql lines in `notifications-cron.sh`). Live
  run: the first pass created 2 findings, the second 0 (idempotent) with one
  settings row per lot.
- Gatekeeper (2026-11-12): migration `0110` applied live, **1379 tests** green,
  coverage 79.6% (application 92.3%, domain 60.5%), `flutter analyze` clean,
  SQL suite over `0001`-`0110`, web rebuilt and republished (`/reserve` 200),
  release APK installed and launched on the connected phone.
- Left open: the widget tests listed for the settings sheet edge cases and the
  audit deep-link navigation are covered only by review; `flutter test -d linux`
  was not run.

## Occupancy forecast (2026-11-12, `0109`)

- Algorithm in five lines: `occupancy_grid` rebuilds the hourly net occupancy
  per group from `entry_time`/`exit_time` (a stay is capped at **72 h** so one
  forgotten gate cannot poison the profile); `refresh_occupancy_profile` stores
  `percentile_cont(0.5)` per (group, weekday, hour) over the last K
  same-weekday days, skipping dates before the lot's first session;
  `forecast_compute` adds `(live - profile_now) * w^hours_ahead` (w = decay/100,
  default 0.85), clamps to capacity and reports the first crossing as `full_at`;
  confidence comes from the smallest sample count used; below `min_samples` the
  group is omitted and the status says `insufficient_history`.
- `forecast_compute(p_lot, p_horizon, p_now)` takes `p_now` explicitly because
  `now()` is constant inside a transaction: the SQL tests replay a fixed
  Wednesday 14:20. Do not "simplify" it to `now()`.
- **`public_availability` is now a wrapper**: edit `public_availability_base`
  for any change to its body, never the wrapper, or the forecast key is lost.
  The rename block is guarded so a re-run cannot rename the wrapper.
- The forecast is **not cached**: `DashboardSnapshot` is untouched, a stale
  (offline) dashboard renders no card and `_fromCache` yields
  `OccupancyForecast.unavailable`. The backtest and the public strip are online
  only.
- The public block is an allow-list (`group, confidence, full_now, full_at,
  hours[{hour, level}]`): no capacity, current, samples or session data, and
  any failure inside it yields `unavailable` so it can never break booking.
  Public visibility defaults to **on** (`public_enabled`), because there is no
  settings UI in this change; turn it off with
  `select set_forecast_settings('{"public_enabled": false}')`.
- Holidays are **out of scope** (the median absorbs isolated ones and the live
  blend corrects today within hours). Reservation holds are not subtracted, so
  a lot can look "not full" while bays are held (the public strip carries a
  disclaimer).
- `refresh_occupancy_profile` runs from `jobs.sh` /
  `notifications-cron.sh` with no arguments (the `run` helper passes none) and
  skips a lot whose profile is newer than six hours unless forced.
- Note for testers: the median of an **even** sample is the average of the two
  middle values, so the design's worked example yields `35.50` (35 and 36), not
  `35.00`; the test pins 35.50.
- Gatekeeper (2026-11-12): migration `0109` applied live (504 profile rows for
  lot 1), `public_availability(1).forecast.status = insufficient_history` for
  the dev data, **1351 tests** green, coverage 79.7% (application 92.2%,
  domain 60.8%), `flutter analyze` clean, SQL suite green over `0001`-`0109`,
  web rebuilt and republished (`/reserve` 200), release APK built and installed
  on the connected phone (`pro.devpaul.parking_management`).
- Not done: the 50 000-session benchmark of task 1.3 and the remaining widget
  tests of sections 4.2/6.1 (the entities, cubits and the reports section are
  covered; the home card and the public strip are covered by review, not by a
  widget test yet).

## Booking waitlist (2026-11-11, `0106`-`0107`)

- An offer **is a real hold**: `category_reservations` with
  `source = 'waitlist'`, inserted after `reservation_capacity_check`, so every
  capacity counter already counts it and an offer cannot overbook. Claiming
  extends the same row and flips `source` to `public`; from then on it is a
  normal web booking (`public_cancel_reservation`, the "Web" badge,
  `report_reservations.public`).
- Dispatch rules: FIFO `(created_at, id)` per `(lot, group)`;
  `ParkingFullError` exits the loop, `CategoryFullError` /
  `VehicleAlreadyInsideError` skip that turn and keep the order; an entry whose
  plate already holds a space is expired on the spot. The loop is capped at 50
  turns per call and tracks tried ids in memory (never by touching rows).
- Triggers (session closed, hold released, bay back in service, capacity
  raised) call `waitlist_try_dispatch`, which uses
  `pg_try_advisory_xact_lock` and **never** waits: a blocking wait inside
  `check_out` could deadlock with a `check_in` of the same plate. A miss (or any
  exception) inserts a row into `waitlist_kicks` and the origin write succeeds;
  `waitlist_dispatch_all()` drains the kicks and then every queue.
- Lock order: always the waitlist entry first, then the reservation; the group
  lock (`hashtext('group:<lot>:<group>')`) before any category lock. Advisory
  locks are re-entrant per session, so a trigger fired inside a transaction
  that already holds the group lock goes straight through — that is why the
  "held by someone else" case cannot be simulated in a single test transaction
  (it is covered by the kick-table assertions and the job drain).
- Expiry is **status-based**, not grace-based: `waitlist_expire()` sets the hold
  `status = 'expired'` explicitly so an unclaimed offer frees the space at
  `offer_until`, then dispatches. It also reconciles: a hold `used` (the
  customer walked in) becomes `claimed`, a `cancelled`/`expired` hold closes the
  turn.
- `waitlist_enabled` is off by default; with it off every RPC refuses or reports
  `enabled = false`, the triggers return at once and the page is unchanged.
- Jobs: `jobs.sh` and `notifications-cron.sh` run `waitlist_expire`,
  `waitlist_dispatch_all` and `purge_waitlist` after `expire_reservations`. With
  the default 300 s interval a job-only dispatch is at most 5 minutes late
  against a 15 minute claim window; lower `JOBS_INTERVAL_SECONDS` if the site
  relies on the fallback.
- WhatsApp: template `waitlist_offer`, params `[name, plate, deadline "HH24:MI"
  in the lot timezone, lot, code]`; only queued when `whatsapp_auto`. Claim
  queues the existing `reservation_confirmed`.
- `0107` re-declares `report_reservations` only to add `and r.source <>
  'waitlist'` to every booking count and the `waitlist` object; forgot it and a
  table shows more bookings than receipts.
- Two pre-existing gaps fixed while wiring this: `whatsapp-dispatch` was not
  allowlisted in `supabase/.gitignore` (never versioned), and the `functions`
  container received no `WHATSAPP_*` variable (the dispatcher would have been
  inert with credentials set).

## Offline conflict resolution, database half (2026-11-11, `0105`)

- `vehicles`, `tariffs`, `categories` and `parking_settings` have `version`
  (default 1). `row_version_guard()` bumps it only on a real change (a no-op
  update keeps it) and ignores a client-supplied value, so an offline base can
  be checked with `version=eq.<n>`: zero rows means someone else changed the
  row.
- `parking_settings.row_version_required` plus the `row_version_enforcement`
  trigger refuse a direct table write without the `x-versioned-write` header;
  `/rpc/*` paths are exempt. `set_row_version_policy(boolean)` (lot admin)
  turns it on, and only after `min_app_version` is set (an old build cannot be
  locked out). Off by default.
- `request.path` was verified as a PostgREST GUC in the suite by setting it
  explicitly; with an empty path the guard does nothing.
- Client core ready: `planMerge` (three-way merge; `null`/`''` and numeric
  equality, fields the server already has are dropped), `VersionConflictFailure`
  (extends `Failure`, carries the server row; the code is not in `_domainCodes`
  because the helper builds it) and `updateVersioned`/`deleteVersioned`
  (`version=eq.<base>` filter, zero rows decides conflict vs permission vs
  legacy not-found). Four ARB keys map the new codes.
- Queue mechanics: `enqueue` coalesces patches of the same row keeping the
  **old** base (and refuses to coalesce into a conflict/dead letter; check-in
  and check-out are never coalesced; settings coalesce per `lot_id`), success
  settles instead of removing (an edit coalesced during the replay survives),
  and a parked conflict is serialised with `deadLettered: true` so an older
  build skips it, while reading it back with `needsResolution: true` wins.
- Legacy entries (no `baseVersion`) replay with no version filter: that single
  edit stays last-write-wins. The client sends `x-versioned-write: 1` on every
  request, so turning `set_row_version_policy(true)` on does not lock out this
  build. Procedure to enforce: set `min_app_version` in Ajustes, then
  `select set_row_version_policy(true)` as a lot admin.
- `mapSupabaseError` passes an already typed `Failure` through unchanged; without
  that, every remote data source flattened `VersionConflictFailure` into
  `ServerFailure`.
- `PendingMutation` now carries `baseVersion`, `baseSnapshotJson`,
  `needsResolution`, `conflictKind` and `serverJson`, with `state`
  (pending/conflict/deadLetter), `asConflict` and `rebased`; legacy JSON loads
  as a pending entry and a conflict is written as `deadLettered` for older
  builds but read back as a conflict.
- Outbox: `listConflicts()` and `settle(key, expected)` (removes only an
  unchanged entry, so a coalesced edit survives); pending and dead letters
  exclude conflicts. `MutationReplayer.adoptServer` (no-op by default).
- `SyncService`: `VersionConflictFailure` is handled before validation —
  disjoint fields auto-apply and rebase the entry (max 3 rounds), a server that
  already has mine removes it and adopts the row, overlapping fields or an
  edit/delete mismatch park a conflict, `delete` of a vanished row succeeds.
  `resolve(key, ConflictResolution)` (see below) rebases on the server version
  or adopts and removes.
- Vehicles are wired: `Vehicle.version` (entity, DTO and Hive adapter), the
  remote update/delete send it through the versioned helpers, the repository
  refuses an edit while the row has a parked conflict (`ConflictPendingError`)
  and parks an online conflict with the server row, the replayer sends the base
  and implements `adoptServer`, and the edit dialog passes
  `existing.version`. The client also sends the `x-versioned-write` header.
- Tariffs are wired like vehicles: `Tariff.version` in entity/DTO/Hive, the
  remote update/delete send it, the repository sends the cached version
  (`command.baseVersion` when the editor has it), parks an online conflict with
  the server row, refuses edits while it is pending, stores the base and the
  snapshot offline, and the replayer adopts the server row.
- Categories are wired too (5.3): `Category.version` in entity/DTO/Hive, a
  public `patch(id, fields, {baseVersion})` on the remote (with `update` and
  `setCapacity` as thin wrappers), a single repository `_patch` that sends the
  cached base, parks conflicts, guards pending ones, and queues the **whole
  row** offline so a rename never drops a queued capacity change. The replayer
  replays that whole payload with the base and adopts the server row.
- Settings are wired (5.4): `ParkingSettings.version` in entity/DTO/Hive, the
  remote `patch(fields, {lotId, baseVersion})` goes through `updateVersioned`
  (match `lot_id`, same header), and `save` writes **only the fields that
  differ** from the cached row (an empty diff sends nothing, so the form does
  not rewrite the whole row). Text edits therefore cannot clobber a logo
  someone else uploaded: the queued payload is the diff plus `lot_id`.
  Conflicts park with the server row, a pending conflict blocks saving, and
  the replayer sends the base and adopts the server row.
- `mapSupabaseError` now passes an already typed `Failure` through unchanged;
  without it the versioned `VersionConflictFailure` was flattened into
  `ServerFailure` inside every remote data source.
- Conflicts are visible: `SyncStatus` carries the parked conflicts, the cubit
  loads them and exposes `resolve(key, choice)`, and the `SyncBadge` shows a
  merge icon with the count and a dialog offering keep-mine / keep-theirs.
  The field-by-field merge and the per-field dialog are still pending.
- `MutationReplayer.replay` returns `Future<int?>`: entity replayers return the
  version the server assigned (check-in/check-out return `null`, they rely on
  idempotency instead).
- `SyncService.resolve(key, ConflictResolution)` takes the sealed model
  (`KeepTheirs`, `KeepMine`, `MergeFields(mineFields)`, `KeepDelete`,
  `AcceptDeletion`), recomputes `planMerge` from the stored base/server rows at
  resolve time, and rebases only `autoApply ∪ chosen conflicting fields`.
  Invalid combinations throw `StateError`; nothing is dropped silently.
- The conflict UI is complete: `entity_fields.dart` maps every conflictable
  payload key to the label the edit form already uses (`amount` via `Money`,
  times as `HH:mm`, `true`/`false` as `cfYes`/`cfNo`), the
  `ConflictResolutionCubit` tracks a per-field choice (`choices: {field: mine?}`,
  so "theirs" is a choice, not the absence of one) with idle/submitting/done/
  failed states and retry, and `ConflictResolutionDialog` renders the
  base/mine/theirs columns, the auto-merged count, the "changed again" banner
  and the deleted / edited-while-deleting variants. The badge sheet lists the
  conflicts under "Requieren tu decisión" and opens the dialog, remembering the
  server version it showed per entry to detect a re-edit.
- End-to-end flow test `test/features/vehicles/offline_conflict_flow_test.dart`:
  a disjoint change merges silently, keep mine wins through the real dialog, keep
  theirs adopts the server row, a parked conflict is never replayed blindly.
- Gatekeeper after the change (2026-11-11): `flutter analyze` clean,
  **1295 tests** green, coverage 80.8% global (application 91.8%,
  infrastructure 46.7%), `dart run tool/check_coverage.dart` green,
  `supabase/tests/run.sh` green over migrations `0001`–`0105` (scratch
  `postgres:17-alpine` needs `create role anon/authenticated/service_role`
  before the suite, the CI image already has them), web release rebuilt with
  `--no-web-resources-cdn` and republished (`/reserve` 200), release APK built
  (no device attached: not installed).
- Waitlist gatekeeper (2026-11-11): migrations `0106`-`0107` applied live,
  `public_waitlist_info(1)` answers `enabled: false` as shipped;
  **1333 tests** green, coverage 80.1% (application 91.9%, infrastructure
  44.7%), `flutter analyze` clean, SQL suite green over `0001`-`0107`, web
  release rebuilt and republished (`/reserve` 200), release APK rebuilt. The
  manual two-session smoke was not run (see below).
- Task 7.3 (two-browser manual smoke) was not run: no second session was
  available. The same paths are covered by the end-to-end widget test above and
  by the SQL stale-base blocks.

## Period comparison reports (2026-11-11, `0104`)

- `report_period_comparison(months, as_of)` returns the trailing 1..24 calendar
  months, each with `current`, `previous_month` and `previous_year`: revenue,
  entries, exits, `avg_ticket`, `avg_stay_minutes`, `pass_revenue`,
  reservations/used. The running month is cut to the elapsed days
  (`is_partial`), every window says `covered` (the lot's first session is on or
  before it) and `p_as_of` makes the tests deterministic without faking clock.
- Deltas are a Dart rule (`periodDelta`): no chip on a zero, uncovered or
  shorter base, mirroring `TrendCard`. The section keeps its own
  loading/error/empty state and never fails the page; `loadComparison` switches
  6/12 months without emitting `ReportsLoading`.
- CSV/PDF export raw integers and Latin-1 text (no em dash). New indexes:
  `ix_sessions_lot_exit_closed`, `ix_pass_payments_lot_paid`,
  `ix_reservations_lot_from`; the `(lot_id, exit_time)` one was missing.
- Test count: 1200; schema `0001..0104`.

## Owner contact data (2026-11-05)

- `vehicles.owner_name` (`varchar(120)`, trimmed 2..120) joins the existing
  `owner_phone`. Both are optional and admin-editable from the vehicle list
  (edit dialog) and the vehicle history ("Datos del propietario" dialog).
- `update_vehicle_flags` gained `p_owner_name default null` (new 5-arg
  signature; old callers still work) and returns `owner_name`; the
  `vehicle_history` JSON exposes it too. `null` keeps the value and an empty
  string clears it, same as notes/phone.
- App write path: `UpdateVehicleCommand.ownerName/ownerPhone`; `null` keeps the
  stored value and an empty string clears it. Direct PATCH (0075 grant) sends
  JSON `null` to clear. Covered by repository, DTO, dialog, history and SQL
  tests. Test count: 993, schema `0001..0079`.

## Monthly pass tariff (2026-11-05)

- `MonthlyPassesCubit` now takes an optional `TariffRepository` (DI passes the
  real one), loads tariffs with the vehicles and exposes
  `monthlyTariffByCategory`/`monthlyTariffFor`. The pass dialog prefills the
  amount from the active `monthly` tariff of the selected vehicle's category,
  re-prefills when the vehicle changes and offers "Usar tarifa mensual (…)"
  (editing keeps the saved amount until the button is used).
- No schema change: the pass still stores its own amount; the tariff is the
  source for the form, not a live dependency.
- Test count: 975.

## Preference persistence (2026-11-05)

- Auto-lock/language/theme/sidebar are **device-local** in Hive
  (`preferences/*`), not in Postgres. `KeyValueStore.get` is synchronous and
  only reads **already-open** boxes; the store opened `preferences` lazily on
  the first `put`, so a cold start silently reset everything to defaults
  (auto-lock back to 5). `HiveKeyValueStore.init()` now opens the box before
  any cubit restores. Covered by a real-Hive restart test.
- Reinstalling the app or clearing data still resets these preferences (they
  are not synced across devices; that is intentional).
- Test count: 972.

## Settings/about navigation (2026-11-05)

- Replaced the sidebar's five preference icons with two footer links:
  **Ajustes** (`/preferences`, operator route) and **Acerca de** (`/about`).
  The drawer mirrors them plus Ayuda (also reachable from Ajustes) and logout.
- `PreferencesPage` holds language, appearance and auto-lock with their pickers;
  it uses `context.push` for Help/About. Tests pin `testApp` to Spanish, so
  changing the language cubit there does not relabel the page.
- About copy: Paul is a **Systems Engineer** with 7+ years in web/mobile plus
  backend/database/infrastructure (not "Flutter only"); the developers card
  lists Paul and Jimmy.
- About shows a **Desarrolladores** card with Paul Realpe (DevPaul) and
  **Jimmy Realpe** (`jimmy-realpe.web.app`), both using the injectable launcher.
- Test count: 971.

## Public QR contact (2026-11-05)

- `public-evidence` now returns `lot` (id, name, phone, whatsapp, address,
  schedule, `logo_url`). The logo is a **public** branding bucket URL built from
  the request host (`/storage/v1/object/public/branding/<logo_path>`), so the
  customer can load it without auth. Missing logo falls back to the parking icon.
- The public page header shows logo + name + address/schedule, plus Call
  (`tel:`) and WhatsApp (`wa.me` with the plate prefilled) buttons. The plate is
  still the access key; contact data only appears after unlocking.
- Live check: session 55/MJS368 returned the lot and a 200 logo URL.
- Test count: 968.

## Public QR summary (2026-11-05)

- `0077_public_session_summary.sql` adds
  `public_session_summary(p_session_id, p_plate)`: plate-keyed, `security
  definer`, granted to **anon**; returns duration, currency, current fare (or
  `amount_charged` when closed), `has_pass` and the fare breakdown. Wrong plate
  or unknown session returns null.
- `public-evidence` calls the RPC with the service key and includes `summary`
  (failure never hides evidence). The public page shows two `MetricCard`s with
  `Formatters.duration` and `Money.formatAs(currency, amount)`; open sessions
  add "Puede cambiar hasta la salida".
- SQL tests cover authenticated and anon execution plus the wrong-plate case.
  A live call on session 55 (MJS368) returned duration 2349 s, COP 5000.
- Test count: 967.

## Quality ratchet (2026-11-05)

- Contract tests for DTOs/domain parsers (`test/core/contracts`) plus the
  coverage floors in `tool/check_coverage.dart`: global 78 %, application 90 %,
  domain 47 %, infrastructure 38 % (measured 78.5 / 90.7 / 49.0 / 40.0). Raise
  them when a layer improves; generated `.g.dart` and `l10n` stay ignored.
- Test count: 966.

## Network resilience (2026-11-05)

- `ResilientHttpClient` wraps Supabase's `httpClient`: 20 s per-request timeout
  (storage uploads exempt), GET/HEAD retries on timeouts, `ClientException` and
  502/503/504 with linear backoff (2 retries). Writes are **never** retried in
  the transport; idempotency belongs to RPCs/outbox.
- Counters (`NetworkMetrics`: timeouts/retries/failed, process-local) appear in
  `/diagnostics` → "Client network". `setUp(NetworkMetrics.reset)` in tests.
- Sentry is **not** wired yet: it needs a DSN/hosting decision; the existing
  `ErrorReporter` + diagnostics counters are the current observability path.
- Test count: 954.

## Help and version guard (2026-11-05)

- `/help` (operator route) is a searchable help center built from localized
  entries; search matches title **or body** (so short words like "arqueo" match
  several articles), and a non-empty query auto-expands the matching tiles.
  Entry points: drawer and sidebar.
- `0076_min_app_version.sql` adds `parking_settings.min_app_version`
  (`''` or `major.minor[.patch]`, check constraint) and exposes it from
  `public_lot_profile`. `core/version/app_version.dart` compares numerically;
  an empty/invalid minimum never blocks. `VersionBanner` in the shell shows the
  localized warning when the build is older. Settings has the admin field.
- Test count: 950.

## Idle lock (2026-11-05)

- `AutoLockCubit` (device preference `preferences/auto_lock_minutes`, default 5,
  options 0/1/5/15/30) + `AppLockGate` wired through `MaterialApp.builder`.
  Pointer and hardware-key activity reset the clock; a 15 s timer and app
  resume call `check()`. The overlay only shows while signed in, and stays up
  through `AuthLoading`/`AuthFailure` during a PIN attempt.
- `LockScreen` re-authenticates with `AuthCubit.login(username, pin)` (no PIN
  stored locally); 5 wrong attempts sign out. Sign-out from the overlay
  releases it via the gate's auth listener.
- Timeout is chosen from the drawer (`Auto-lock` row) or the desktop sidebar
  (lock icon, bottom sheet); `AutoLockCubit.restore()` runs in the gate.
- Tests: cubit clock/activity/disabled/persistence and gate unlock/wrong-PIN/
  sign-out. Test count 939.

## Vehicle editor (2026-11-03)

- The vehicles list now exposes `EditVehicleDialog` (category/brand/color; plate
  read-only) for admins. `VehiclesCubit` reports `lastAction` (created/updated)
  so the page shows "actualizado" instead of the create/check-in prompt.
- `0075_vehicle_update_grant.sql` adds the missing `UPDATE` grant on
  `public.vehicles`; the `vehicles_admin_write` policy already limited writes to
  admins (SQL test proves admins update 1 row, operators 0).
- Test count: 931.

## Production guards (2026-11-03)

- `0074_statement_timeouts.sql` bounds PostgREST requests: authenticated
  15 s / idle 30 s, anon 5 s / idle 15 s. Role settings live in `rolconfig`
  and apply at login; `SET ROLE` does **not** re-apply them (assert via
  `pg_roles.rolconfig`, not `current_setting`).
- CI builds the **release** APK too (R8/tree-shaking); a local release build
  passes (`app-release.apk`). R8 rules live in `android/app/proguard-rules.pro`.
- Test count at this point: 930.

## UI kit pass (2026-10-28)

- New shared widgets, documented in [`docs/ui-kit.md`](ui-kit.md): `SectionHeader`
  (icon chip + title/subtitle + trailing action), `MetricCard` (label, tabular
  value, caption, tonal icon, 48 dp when tappable), `FilterBar` (search/filters
  card with summary + clear action), `SkeletonCardList`/`SkeletonTable` next to
  `SkeletonList`, and stronger `EmptyState`/`ErrorState` (title + tinted icon +
  explicit CTA/retry). `AsyncEmpty` now forwards an optional `title`.
- Rules: no private `_SectionHeader` clones; list screens put search+filters in
  `FilterBar` and keep the count in its `summary`; pages use a skeleton that
  matches the geometry (rows, cards or table); empty states always offer the
  next step; errors only show localized messages with retry.
- Module changes: notifications grouped by day with an unread filter + CTA;
  audit has a filter card, action chips and a before → after field dialog; users
  gain search, initials avatars and role chips; records moved exports to one
  menu and filters into a card; home has quick-action tiles; vehicle history
  uses metric cards; shifts/spots/check-in use card skeletons and empty states;
  settings reuses `SectionHeader`.
- Currency labels no longer hardcode COP (`Valor`, `Descuento`, `Base inicial`);
  the symbol comes from `Money`.
- Gotcha: a lazily built `ListView` only builds visible children, so tests that
  assert the last row must use a tall viewport or scroll before asserting.

### Production hardening (2026-10-29)

- `0069_scale_hardening.sql`: `pg_trgm` GIN on `vehicles.plate` (records/history
  use `ILIKE '%term%'`), lot/entry, pass/lot/end, active-reservation and
  notification/lot/user/date indexes, plus guarded checks for pass windows,
  pass amounts and `amount_charged`. `rpc_test.sql` asserts the indexes and the
  three constraints; the local DB was migrated and the indexes verified.
- `RouteErrorPage` + `go_router` `errorBuilder` replace raw router exceptions on
  unknown/deep-link paths, with a home CTA (router test).
- `/about` shows `FLUTTER_BUILD_NAME (FLUTTER_BUILD_NUMBER)`.
- RLS guard: `rpc_test.sql` requires RLS on every `public` table; `0070` locks
  `public.schema_migrations` (RLS on, no anon/authenticated grants).
- Ops hardening (2): `0071` schedules audit/WhatsApp retention in pg_cron (the
  host cron already called them); `BACKUP_KEEP=N` prunes old archives; CI now
  builds the Android debug APK as well as web.
- Ops hardening: `supabase/backup.sh` validates the dump with `pg_restore
  --list` and writes `SHA256SUMS`; `tool/evidence-web.nginx.conf` sends
  nosniff/referrer/frame/Permissions-Policy headers plus gzip (headers are
  repeated in the asset location because nginx drops inherited add_header).
- Coverage ratchet: `flutter test --coverage` + `dart run
  tool/check_coverage.dart` (global 70, application 90, domain 35,
  infrastructure 25; generated/l10n ignored). CI pins Flutter 3.50.0-0.1.pre,
  the local beta.
- `docs/production-readiness.md` is the go-live checklist (SLOs, infra, schema
  guards, security, resilience, observability, release/rollback, limits);
  linked from `docs/README.md` and `AGENTS.md`.

### UI batches (2026-10-29)

- Settlement: segmented payment methods, tonal cash panel (`Money.format` +
  currency symbol), inline error banner and `Money.parse` for discounts.
  Notifications add an app-bar type filter (`monthly_pass` covers expiring and
  renewed).
- Reports: presets + date picker + "all sites" chip in one `FilterBar` with the
  period as summary. Its test scrolls in 40 px `jumpTo` steps: the lazy list
  disposes rows and overshooting makes `scrollUntilVisible` throw "No element".
- Shift: opening form header with hint and currency prefix; closed card with a
  balanced/warning chip and expected/counted `MetricCard`s. A 4-across home KPI
  grid was tried and reverted (cards overflow their internal rows at the 1080
  content cap).
- Diagnostics: health banner above the metrics (`alerts == 0` → success, else
  "N puntos requieren atención"). It uses `health_and_safety_outlined` /
  `report_problem_outlined` because the a11y test counts
  `warning_amber_outlined`.
- `DialogHeader` (tonal icon + title + optional hint) titles the user, vehicle,
  tariff, reservation, pass, site and capacity dialogs.
- Public developer page at `/about` (`route_access.aboutPath`, allowed in
  `authRedirect`): DevPaul identity, links and authorship/rights notices; logo
  at `assets/branding/devpaul.png` (512 px, registered in pubspec). Entry
  points: drawer, desktop sidebar info button (`aboutDeveloper` tooltip) and
  login footer; links use the injectable `AboutLinkLauncher` seam.
- Test count: 835.
- **Centering fix (2026-10-28)**: `CenteredScrollable` now enforces
  `minWidth` equal to the viewport, otherwise its scroll child shrank to the
  widest line and the empty/error block drifted left on wide pages (the
  monthly-pass/reservation screenshots). Covered by the UI-kit test that
  asserts icon/message/action share the viewport center. Test count 823.
- **Notifications/shift history (2026-10-28)**: notification metadata appends a
  localized type label (`notifType*` keys); shift history cards use a
  balanced/warning avatar and a two-line subtitle. Test count stays 822.
- **Public pages/history (2026-10-28)**: `/policies` has a brand hero plus
  numbered clauses (split the rendered policy by lines; first line is the
  heading), `/evidence` gates the plate in a centered card, both load with
  `SkeletonCardList`; vehicle history joins session cards with a timeline rail
  (open dot uses `tertiary`, closed `primary`).
- **Check-in/settings (2026-10-28)**: the check-in form is sectioned
  (vehicle/evidence) and starts with a pulse chip (`parkedCount` + active
  reservations); the submit button is an icon button with a 48 dp target.
  Settings adds a horizontal chip index on ≥ 720 px that uses
  `Scrollable.ensureVisible` with per-section `GlobalKey`s. Test count 822.
- **Core flows polish (2026-10-28)**: check-out wraps search + QR in a
  `FilterBar` with the inside count and renders sessions as cards (the leading
  avatar is hidden below 600 px because it squeezed the status chips);
  `StatusChip` truncates its label so chips never overflow; the empty lot has a
  title/hint/check-in CTA; settings opens with a branded header card. Test
  count 821.
- **Dashboard/list polish round 2 (2026-10-28)**: reports and diagnostics use
  `MetricCard` summaries and `SectionHeader` blocks (diagnostics labels were
  split into summary vs section so tests can tell them apart);
  categories/tariffs/vehicles/sites are cards with tonal avatars (vehicles add
  a `FilterBar` count); contact is a card; the open shift shows a status chip.
  Lazy `ListView`s mean bottom sections need a scroll/tall viewport in tests.
- **Preferences placement (2026-10-28)**: the phone app bar only carries the
  notification bell and `SyncBadge`. Language/appearance/sign-out live at the
  end of the drawer list (`_DrawerPreferences`, bottom-sheet pickers, current
  value as subtitle) and the drawer header has a close (X) button; on desktop
  they sit in the sidebar footer via `_Preferences`. `pumpApp` now accepts a
  `themeCubit` so tests can assert those rows; without the cubits the rows are
  hidden, so isolated pages stay testable.
- **Scan shortcut (2026-10-28)**: the shell FAB is hidden whenever
  `isManagementLocation(location)` (any `managementDestinations` entry) so
  admin/reference screens stay clean; it remains on home, check-in/out,
  records, notifications, contact and vehicle history.
- **Sidebar (2026-10-28)**: tonal logo mark + role dot, gradient surface,
  rounded nav pills with accent bar, management accordion with count badge and
  indented guide line, site card and user card with online dot. Keys/tooltips
  and the persisted `sidebar_collapsed`/`sidebar_management_open` preferences
  are unchanged (shell tests depend on them).
- **Login and sparse screens (2026-10-28)**: the sign-in page splits into a
  brand panel + form card from `Layout.railBreakpoint` (and ≥ 560 px tall),
  keeps the PIN obscured with an eye toggle, renders failures as an inline
  error banner (live region) and shows language/theme only when those cubits
  are provided (tests omit them). Reservations and monthly passes now open with
  metric cards, a `FilterBar` (search + state chip), section headers and an
  empty state with the create/clear CTA; categories and tariffs do the same.
  `debugShowCheckedModeBanner` is off, so dev builds no longer show the banner.

## Currency and language (2026-10-28)

- **Currency** (`0068`): `parking_settings.currency` (`COP` default, `USD`,
  check constraint); `public_lot_profile` exposes it. Amounts stay integers in
  the currency **minor unit** (COP pesos, USD cents) — never floats, never a
  second column. `Money` (`core/money`) is ambient: `BrandingCubit` calls
  `Money.configure(Currency.fromCode(settings.currency))` on cache and fresh
  loads, and Ajustes reloads branding after saving, so every screen, PDF,
  thermal receipt and CSV picks it up without threading a currency. Use
  `Money.format` / `Money.parse` / `Money.input` / `Money.major`; `CopFormatter`
  and `Formatters.money` delegate to it (legacy call sites are fine).
  Money inputs use `moneyInputFormatters()` (digits plus `.`/`,`) and validate
  with `Money.parse`. `Money.major` is what CSV exports write (`50.50`), while
  screens/receipts use the symbol (`US$50.50`). Cash denominations come from
  `Currency.denominations` (COP notes/coins vs USD 100 → 0.01).
- **Language** (`LocaleCubit`, Hive `preferences/locale`): `null` follows the
  system, otherwise `es`/`en`. It is a **device** preference, not per lot; the
  translate button in the home app bar opens system/Español/English. Tests that
  omit the cubit keep receiving `defaultLocale` (Spanish) from `ParkingApp`.
  Test bindings default to the system locale (`en`): assert Spanish strings only
  after pinning the cubit.
- Records exports: `recordsCsv` writes major units; the PDF and receipts are
  symbol-aware through `Money`.

## Operator UI + realtime (2026-10-28)

- **Capacity is the bay count** (`0060`): the editor shows `drawn / configured`
  per group, only lets you add up to the target and refuses deletions below it
  (lower the capacity in Ajustes first); the server enforces the same with
  `SpotCapacityReachedError`/`SpotCapacityRequiredError`. `capacity_snapshot`
  exposes `car_target_capacity`/`moto_target_capacity` (raw settings) next to
  the derived `car_capacity`, because once bays exist the latter reports the
  drawn count; the editor targets the former. The editor and the board share
  `SpotCellView` (72 px in the editor; the board scales 56–72 px to fit the
  card, same 6 px gap) so the dashboard mirrors the layout exactly. Empty holes
  use the same size as filled bays (no extra margins). `assign_session_spot` and check-in still use the drawn bays.
- Records (`/records`, `0062` `session_records`): the site's session log with a
  debounced server-side plate filter and paging; the header total answers "how
  many times did it enter". Rows open `/history?plate=` for the per-vehicle view
  (visits/spend). Operators can access it (`operatorRoutes` includes
  `/records`), and it sits in `primaryDestinations` (6 items on the phone bar).
  `session_records` (`0063`) also takes an inclusive business-date range
  (`p_from`/`p_to`); exports use `RecordsCubit.exportAll()` (pages server-side,
  cap 2000) with `recordsCsv` (clipboard) and `buildRecordsPdf` (share sheet).
- Legal policy (`0065`): `parking_settings.legal_policy` seeded with
  `default_legal_policy()`, editable in Ajustes (multiline + reset + preview),
  tags rendered by `renderPolicyTemplate`; `/policies?lot=..` is public and reads
  `public_lot_profile` (anon, identity/contact/policy only). The evidence page
  links to it when the function returns `lot_id`.
- Public evidence: `/evidence?session=..` is a **public route** whose gate asks
  for the plate (the link never carries it);
  (`authRedirect` allows it) backed by the `public-evidence` Edge Function
  (service role, verifies session + plate, signs Storage URLs for 1 h; uses the
  caller host so the links are reachable). Receipts print a big check-out QR
  (plate) and a smaller evidence QR; `APP_URL` (`--dart-define`) builds the
  link and the QR is omitted when unset. Deploy the public page with LAN/public
  Supabase URLs for customers. Dev sharing: build it with
  `flutter build web --release --output build/web-public
  --dart-define=SUPABASE_URL=http://<lan-ip>:8017 --dart-define=ANON...` and serve
  it from Docker (host ports are firewalled, Docker-published ones are not):
  `docker run -d --name parking-evidence-web -p 8080:80 -v $PWD/build/web-public:/usr/share/nginx/html:ro -v $PWD/tool/evidence-web.nginx.conf:/etc/nginx/conf.d/default.conf:ro nginx:alpine`.
  The nginx config falls back to index.html (path URL strategy). The app prints
  `APP_URL=http://<lan-ip>:8080`.
- Video evidence (`0064`): one optional clip per check-in (`p_videos`), same
  `evidence` bucket and `evidence_photos` rows with `kind='video'` +
  `duration_seconds`; the bucket accepts mp4/quicktime/webm up to 50 MB. The
  client records with `image_picker.pickVideo(source: camera, maxDuration: 60s)`
  (web falls back to the file picker), persists it for offline replay via the
  new `PendingPhotoStorage.persistVideo/loadVideo`, and shows the count on the
  space sheet.
- Settings hides the per-group out-of-service counters once that group has a
  map (they are a legacy count; with a map, maintenance is per bay). The form
  is sectioned and spaced; fields need `Space.md` between them, helper lines
  must reserve space (`helperMaxLines: 2`).
- **Physical map** (`0058`/`0059`): `parking_spots` (code, group, row/col,
  active) authored in `/spots` by admins (`save/delete_parking_spot`, audited).
  A group with spots derives capacity from its active bays; without spots it
  falls back to Ajustes. `check_in(p_spot_id)` validates lot/group/active/free
  or auto-assigns the first free bay (row, col); `assign_session_spot` moves a
  car. The board paints the real map and the check-in picker offers the group's
  free bays ("Automático" sends null). Delete keeps history (`spot_id` null).
  The migration runner now grants `supabase_admin` to `postgres` because a
  manual apply left `check_in` owned by the admin role, blocking a signature
  change — keep that grant in `supabase/migrate.sh`.
- **Space board** (`slot_board`, `0052`): virtual capacity cells with four
  states (free / occupied with plate + live elapsed / reserved / striped
  maintenance), icon filters, 44x48 targets, and a sheet with the exact entry
  time, a 1 s clock, the server fare and a direct exit. Admins release holds
  from the reserved cell (id resolved from `listActive` by plate + expiry).
  Component spec: [`docs/slot-board.md`](slot-board.md).
- **Money**: `fare_breakdown` (`0053`) is the only fare math; `calculate_fare`
  wraps it and `check_out_preview` returns time, day/night hours, rates, days,
  daily cap and total. Never re-implement fares in Dart; the settlement dialog
  renders those components, and a failed preview still allows charging.
- **Out-of-service** (`0054`/`0055`): `car_out_of_service` /
  `moto_out_of_service` on `parking_settings`; `usable_capacity()` gates the
  capacity trigger, `create_reservation`, `capacity_snapshot` (`*_available`)
  and the board. A group with every spot out of service is **full**, not
  unlimited; the settings form rejects a count above the capacity.
- **Touch cabins**: `PlateKeypad` (check-in field and check-out search, edits the
  shared controller) and known-plate suggestions after two characters.
- **Cash**: close/adjust dialogs show the expected cash and a live difference,
  plus a COP denomination counter (`CashCountSheet`) that fills the counted
  amount.
- **Realtime activity** (`0056`): every check-in/out notifies **all active lot
  members** with `action`, `session_id`, `plate`, `actor_name`, `actor_role`
  and (exits) `amount_charged`. The shell composes the snackbar with l10n from
  the payload; `LocalActivity` suppresses the acting device's own echo for 30 s
  (the inbox keeps the row). The arrival also **refreshes the screen**: the
  shell reloads `DashboardCubit` + `ShiftCubit`, and
  `RealtimeActivityListener` reloads the check-out list (keeping the search) and
  the check-in open sessions/holds, so data does not stay stale on the other
  device. The first version only showed the snackbar and the dashboard kept
  showing the old counters: a realtime signal that implies changed data must
  **also refetch** the cubits that own it.
- **0057 fixed the blocker**: the notifications policy used
  `current_lot_id()`, which Realtime evaluates **without** the lot header, so
  the channel died silently with `LotRequiredError`. Policies read by
  Realtime/Storage must use `can_read_lot()` / `can_read_evidence()`. Verified
  live with a `websockets` `phx_join` + `postgres_changes` probe.
- **Test flake fixed**: `rpc_test.sql` pins `timezone = 'America/Bogota'` so
  `current_date` is the business day (the suite failed between 00:00 and 05:00
  UTC, evening in Bogota).

## Invariants worth re-reading

- Active lot = `x-lot-id` header validated by `current_lot_id()` against
  `lot_members`; missing header falls back to the lowest membership. Client
  lot ids are only trusted through `resolve_lot()`.
- Queued mutations capture `lot_id` at enqueue time; replays land in the origi-
  nal site even after a lot switch.
- Lot-scoped Flutter caches are namespaced (`categories`, `tariffs`,
  `monthly_passes`, `notifications`, settings key `current_<lot>`, logo
  `<lot>_<version>`). Vehicles stay global (a plate can park anywhere).
- Receipts print the active lot's `parking_settings`; thermal labels come from
  `ReceiptLabels` (es/en), ASCII-only.
- Cash/shift actions are disabled offline with a banner and never queued.
- Auth: GoTrue only; `admin-users` Edge Function owns user CRUD and accepts
  `lot_id` (assigns membership, drops the seeded default lot when creating in
  another site).

## Documentation map

`docs/README.md` indexes the set: `project-overview.md` (executive summary),
`environment-guide.en.md` / `environment-guide.md` (onboarding, EN/ES),
`setup-local.md`, `setup-cloud.md`, `deployment-requirements.md` (hardware
minimum/recommended, evidence-based disk math, OS/network/TLS/security, cloud
sizing and go-live checklist — English), `architecture.md`,
`infrastructure.md`, `database.md`; root `QUICKSTART.md` (commands) and
`CHANGELOG.md` (changes + migration history). Diagrams are Mermaid in
Markdown; update the diagram with the code change (new table → `database.md`,
new service/port → `infrastructure.md`, new flow → `architecture.md`).

## Commands

```bash
# Flutter
flutter test
flutter analyze
flutter build web --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...

# Local stack (repo root)
docker compose up -d                 # gateway/studio on :$API_GW_HTTP_PORT (8017)
docker compose up -d supabase-migrate && docker compose logs --tail=5 supabase-migrate
docker compose restart functions     # after editing supabase/volumes/functions

# SQL suite against a scratch database
PW=$(grep -E '^POSTGRES_PASSWORD=' .env | cut -d= -f2-)
docker exec supabase-db psql -U supabase_admin -d postgres -c "drop database if exists sql_test;"
docker exec supabase-db psql -U supabase_admin -d postgres -c "create database sql_test owner supabase_admin;"
docker run --rm --network parking_management_default -v "$PWD/supabase:/work" \
  -e PGHOST=supabase-db -e PGUSER=supabase_admin -e PGPASSWORD="$PW" -e PGDATABASE=sql_test \
  postgres:17-alpine sh -c "cd /work && sh tests/run.sh"

# Realtime probe (verified 0056/0057): websockets phx_join on
# ws://localhost:8017/realtime/v1/websocket, then a check_in must produce a
# postgres_changes payload for the member (no x-lot-id header in that path).

# Local admin login: admin / 123456 (6-digit PIN, email admin@parking.local)
```

## Gotchas learned the hard way

- `parking_settings.id` was a manual singleton; `0023` converts it to an
  identity column and calls `setval`, otherwise the second lot collides.
- Never name a PL/pgSQL variable `current_role` (SQL keyword): the `select into`
  silently ignores it. Use `existing_role`.
- PostgREST caches the schema: after adding an RPC, apply the migration and wait
  (or restart) before calling it, else `PGRST202`.
- `SupabaseClient.headers` is an unmodifiable getter plus a setter; assign a new
  map to change `x-lot-id` (there are no per-request headers in `rpc()`).
- `alter table ... add column lot_id integer not null default 1 references ...`
  backfills in one statement; that is how the lot migration stays reversible.
- `create or replace function` fails if the signature changed; drop the old
  signature explicitly (as `0025` does for check-in/check-out).
- Hive keys for lot-scoped caches are strings (`<lot>_<id>`), so no adapter
  regeneration is needed when the entity has no `lot_id`.
- Web push needs HTTPS (service-worker origin) and operator-provided VAPID/FCM
  credentials; without `WEB_PUSH_VAPID_PUBLIC_KEY` the inbox toggle is hidden.

## Hardening pass (latest)

- Branding is per lot: `0027` scopes `set_branding_logo` to the active lot,
  the client uploads `branding/logo_<lotId>`, and the shell/auth reload
  `BrandingCubit` on a lot switch.
- Evidence objects: `storage.objects` read policy now joins
  `evidence_photos` → `parking_sessions` and requires the active lot; a SQL
  regression guard asserts the policy mentions `current_lot_id`.
- CI runs on `feature/**` too; `.env.example` sets `PASSWORD_MIN_LENGTH=6` and
  `RATE_LIMIT_HEADER`, and the auth service passes `GOTRUE_RATE_LIMIT_HEADER`.
- `web/manifest.json`, `web/index.html` and the Android label no longer ship
  Flutter defaults.

## Operational batch (latest)

- PDF export: `buildRevenueReportPdf` (reports, includes the per-site
  breakdown) and `buildShiftPdf` (arqueo) share through `printing`;
  `sharePdfBytes` / `pdfFileName` live in `core/receipt/pdf_share.dart`.
- Shift history filters: `list_shifts(p_limit, p_start_date, p_end_date)` (lot
  implicit) + a date-range picker in the admin history; clearing is explicit.
- Retention (`0028`): `expire_reservations`, `purge_stale_notifications` and the
  existing idempotency purge, all called by `notifications-cron.sh`. pg_cron is
  NOT available in this image's `parking` database (it can only be installed in
  `postgres`), so scheduling stays in the host cron; the README documents how
  to enable pg_cron if the deployment supports `cron.database_name`.

## Automated WhatsApp (latest)

- `0042`: `parking_settings.whatsapp_auto` + `whatsapp_messages` (pending/sent/
  failed, attempts, error, lot) and `enqueue_whatsapp_message` (operators; only
  when the site enabled the flag), `purge_whatsapp_messages(90)` in the cron.
- `whatsapp-dispatch` (service-role) sends Meta templates `receipt`/`pass_expiry`
  with positional body params; retries 3 times. No credentials → `configured:false`.
- App: `BrandingCubit.settingsOrNull.whatsappAuto` decides between enqueue
  (`whatsappQueued` snack) and `wa.me`; `CustomerMessageRepository` is the port.
- Passes/history UI tests cover both branches (fake repo + branding).
- `/diagnostics` shows the queue (pending/failed/sent 24 h) and the recent
  messages; `healthcheck.sh` warns on failed ones; `diagnostics.sql` has a
  matching section.

## WhatsApp receipts (latest)

- `0041`: `vehicles.owner_phone` (+ check 7–15 digits) and
  `update_vehicle_flags(plate, blacklisted, notes, owner_phone)` (old 3-arg
  signature dropped); `vehicle_history` returns `owner_phone`.
- History: phone chip (opens a greeting) or "Add phone"; closed sessions have a
  chat icon that builds `receiptWhatsappMessage` and opens `wa.me` with text.
- `whatsappUrl(raw, text:)` encodes the message; launching failures show a snack.
- Pass expiry: `Vehicle.ownerPhone` reaches the passes list (vehicles are
  loaded there); active passes with a phone offer a reminder built by
  `monthlyPassWhatsappMessage`. Launching lives in
  `core/utils/whatsapp_launcher.dart` (shared with the history).

## Ticket reprint (latest)

- `0040`: `vehicle_history` sessions include `discount_amount`/`discount_reason`
  so a reprint matches the original receipt.
- The history tile has a receipt icon (closed sessions with a ticket) that
  opens `showReceiptSummary` with a `ReceiptData` rebuilt from the session and
  the print sheet as `onPrint`.

## Site comparison (latest)

- `0039`: `report_revenue_all` by_lot now includes `tickets` and `avg_ticket`
  and lists every lot via `left join` (zero-revenue sites included).
- `LotComparison` widget (reports) sorts by revenue and shows a bar, the
  percentage of the total and `N exits · average X`; only in consolidated mode.

## WhatsApp round-out (latest)

- `vehicle_ready` template (params: plate) + an action on open sessions with a
  phone; dispatch maps `WHATSAPP_TEMPLATE_READY`.
- `0044`: `report_whatsapp(start, end)` (admin, active lot) with sent/failed/
  pending and by-day; the reports page shows it when there is data.
- Analyzer baseline: 0 non-deprecation infos; the ~112 remaining are SDK
  `deprecated_member_use` from the pinned beta channel.

## UI/UX polish (latest)

- `core/utils/elapsed.dart`: `elapsedLabel` / `isLongStay` (24 h) feed check-out
  and check-in lists; check-out shows a "Más de 24 h" warning chip.
- Monthly passes: `monthlyPassStatus` + `sortMonthlyPasses` (active → upcoming →
  expired, soonest first) and a status chip in the tile.
- `EmptyState` is now used by reservations, lots and audit lists; the home
  "today" card has a quiet-day message when every counter is zero.
- Vehicles: `listPage(plate:)` filters server-side (`ilike`), the cubit debounces
  `search()` and keeps the term across refreshes; the list has a no-match state.
- Reports: segmented presets (Today / 7 / 30 days) next to the calendar; a custom
  range clears the preset. Tests must pass the vertical `Scrollable` explicitly
  (the preset row adds a second one).
- `showReceiptSummary(..., nextActionLabel, onNextAction)` adds a "keep
  working" button (closes the dialog then runs the callback). Check-out uses it
  with `resetActiveSearchField()` (clears + refocuses the visible field).
- `core/widgets/search_field.dart`: shared search input (autofocus only on
  web/desktop so mobile keyboards do not pop up, clear button, `Esc` resets);
  used by vehicles and check-out. The last mounted field registers itself as
  `_activeSearchFocus`; `SearchShortcuts` (wraps `MaterialApp.router`) binds
  Ctrl/Cmd+K to `focusActiveSearchField()` through a `HardwareKeyboard`
  handler, so the shortcut works regardless of focus. Success handlers call `SemanticsService.announce`
  in addition to the snack/dialog.
- Check-in stores `last_plate` in `KeyValueStore` (box `preferences`) after a
  success and offers a repeat chip; guarded by `serviceLocator.isRegistered`
  so page tests can skip it or inject a fake store.
- The shift close dialog result is checked against `expectedCash`; a mismatch
  goes through `ConfirmDialog` (destructive) before `closeShift` is called.
- `ShiftCubit._submit` emits `SubmissionSucceeded(shift)` + `lastAction`
  (`opened/closed/movement/adjusted`) after a confirmed cash action; the page
  announces it and shows an info snack. Do not revert it to `SubmissionIdle`,
  the confirmation depends on the transition.
- The occupancy bar animates through `TweenAnimationBuilder` only when
  `MediaQuery.disableAnimationsOf` is false (same rule as `StaggeredListItem`
  and the skeleton loaders).
- `core/widgets/staggered_list_item.dart` wraps list rows (vehicles,
  reservations) with a one-shot fade+slide keyed by the row id; it renders the
  bare child when `MediaQuery.disableAnimationsOf` is true.
- `core/widgets/plate_input_field.dart` is the single plate input (check-in,
  reservation dialog, vehicle creation): its formatter uppercases and strips
  blanks live and caps at 20, the column width. Do not add another formatter.
- `LotSwitcher` (formerly `LotBar`) is a chip inside the home content on narrow
  screens only; wide screens use `AppSidebar`'s footer (same bottom sheet via
  `showLotSwitcher`). The old shell strip was removed.
- `AppSidebar` (wide shell, ≥900 px): brand + role, Operación/Gestión groups,
  active-site and user footer, and a collapse toggle persisted at
  `preferences/sidebar_collapsed` (264 → 84 px). Content max width is 1080.
  The home app bar titles itself "Inicio" on wide screens (brand lives in the
  sidebar) and the home hides `ManagementShortcuts` there (they are in the
  sidebar); mobile keeps both. The sidebar clips while it animates.
- `ThemeCubit` (`preferences/theme_mode`, system/light/dark) is optional in
  `ParkingApp` so tests stay on the system theme; `ThemeModeButton` lives in the
  home app bar and is hidden when the cubit is not provided.
- `VehiclesCubit.create` reports `SubmissionSucceeded(vehicle)` (update/delete
  stay idle); the page shows a snack with a "Registrar entrada" action that
  pushes `/check-in?plate=` (`onCheckIn` is injectable for widget tests).
- `MonthlyPassesCubit` reports `lastAction` (`created/deleted/payment`) and the
  page confirms it; `update` (activation toggle) stays idle on purpose because
  that tile shows an undo snack. `ReservationsCubit` does the same with
  `created/cancelled`.
- Monthly passes: the page filters passes and pending payments client-side by
  plate (`plateOf`), with `monthlyPassesNoMatch` when nothing matches.
- Users list filters client-side by role with a `SegmentedButton`; the empty
  filtered result uses `EmptyState` (`usersFilterEmpty`), never the "no users"
  message.
- `CheckOutPage(initialQuery:)` + `SearchField(initialValue:)` prefill and
  filter the check-out list from `/check-out?plate=`; the vehicle history sends
  open sessions there (`onCharge` is injectable for widget tests).
- Check-in compares the typed plate (normalized) with `CheckInState.sessions`
  and shows a non-blocking warning (`checkInAlreadyInside`); the submit stays
  enabled because the local list may be stale.
- `CheckInPage(initialPlate:)` prefills the field and runs the lookup on the
  first frame; the router reads it from `/check-in?plate=`. Reservations pass
  their plate to it (`onCheckIn` is injectable for widget tests).
- Reservations: `Reservation.expiresSoon({now, window})` (default 2 h,
  expired holds excluded) drives a warning chip; `sortedByExpiry` returns a new
  soonest-first list used by the page (never sorts the state list in place).
- `0046` rewrites `open_sessions_view` with `has_pass` (same pass rule as the
  preview, lot timezone via a lateral settings join). The list shows a
  "Mensualidad" chip so the car is known to be free before the dialog.
- Check-out stores `last_payment_method` in `KeyValueStore` (box
  `preferences`) only after the server confirms; `_SessionTile` receives the
  remembered method and falls back to cash when it is `monthly_pass` or the
  preview has no pass.
- `reportCsv` (reports) emits `section,label,value` rows with raw numbers and
  RFC 4180 quoting; the page copies it to the clipboard (audit already does the
  same for its own CSV).
- `reportComparisonRows` builds the PDF comparison lines (variation + previous
  total) and returns them empty when the previous window is unknown; the page
  passes `previousTotal`/`deltaPercent` to `buildRevenueReportPdf`.
- Reports load the previous, equally long window in the same `Future.wait`
  (`onError: null`); `ReportsLoaded.previousTotal/deltaPercent` drive the
  `_DeltaRow`. A failed previous window degrades to no delta, never an error.
- `0045` `check_out_preview(session)`: same `calculate_fare` as check-out,
  read-only; the checkout dialog shows the estimate (or pass coverage). The
  cubit returns `null` on a failed preview so the dialog still opens.

## Secrets runbook (latest)

- `supabase/rotate-pin.sh <user> <pin>`: GoTrue admin API with the service key
  (works with no signed-in admin); no audit row — log it manually.
- `supabase/check-secrets.sh`: `.env` mode/placeholders/tracked/`DISABLE_SIGNUP`/
  `PASSWORD_MIN_LENGTH`, exits 1 on failures.
- `docs/runbook-secrets.md`: inventory, quarterly review, PIN/JWT/DB/provider
  rotation (JWT rotation logs everyone out and needs client rebuilds; DB needs
  `ALTER USER` for postgres, supabase_admin, supabase_auth_admin,
  supabase_storage_admin, authenticator) and leak response.

## Restore drill (latest)

- `supabase/restore-drill.sh [backups/<stamp>]`: creates a scratch DB, restores
  with `pg_restore -U supabase_admin --no-owner` (as `postgres` every ACL fails
  — this was a real bug in `restore.sh`, now fixed), compares
  schema_migrations, core RPCs, RLS policy count, `authenticated` grants, row
  counts and the storage tar, then drops the scratch DB.
- `docs/runbook-restore.md`: monthly drill, production restore, new-host
  recovery (keep JWT keys or devices must log in again), rollback and cadence.
- CI's `supabase-e2e` job runs backup + drill, so the dump is exercised on
  every push.

## Product polish (latest)

- Vehicle history: sessions carry `lotId`/`lotName`; the page shows a site chip
  per session and filters locally by site (no extra RPC).
- Home: `dashboard_today()` (active lot, business-timezone midnight) feeds a
  `TodayCard` (revenue/cash/pass/entries/exits). A failing summary degrades to
  zeros instead of hiding occupancy.

## Audit export (latest)

- `0037`: `list_audit_log(limit, start, end, table, actor)` (actor = username,
  case-insensitive) dropped/recreated — PostgREST needs the migration applied.
- `/audit` exports the visible page as PDF (`buildAuditPdf`) or CSV
  (`auditCsv`, copied to the clipboard); actor dropdown derives from the
  loaded page.

## Admin diagnostics (latest)

- `0036`: `diagnostics_snapshot()` (admin) returns counters + storage usage;
  `list_client_error_reports(limit, days)` lists the reported errors.
- Flutter `/diagnostics` (admin nav) renders both; the SQL suite bootstraps
  `schema_migrations` and `storage.objects.metadata` so the snapshot works in
  tests.
- `supabase/diagnostics.sh` remains the shell equivalent; keep counters in sync.

## Evidence retention (latest)

- `0033`: `parking_settings.evidence_retention_days` (0 = keep, ≤3650) + UI
  field in settings.
- `evidence-archive` Edge Function (service-role only, `days=`/`dry_run=`
  params) deletes the Storage object then the row; cron script
  `supabase/evidence-archive.sh` runs daily after the backup.
- `0034`/`0035`: Storage cannot forward `x-lot-id`, so `can_read_evidence(path)`
  (security definer) checks membership instead of `current_lot_id()`. The
  first version returned 500 on downloads — keep the helper.
- Storage answers DELETE on a missing object with 400 + `NoSuchKey`; treat it as
  already deleted.

## Multi-lot contract (latest)

- `0032`: `x-lot-id` is mandatory; missing/forged → `LotRequiredError`. The
  Flutter `AuthCubit` awaits `onSessionReady` (lots loaded → header set) before
  exposing the authenticated state. `notify_overstays` no longer uses
  `current_lot_id()` (per-lot threshold/timezone, all sites), so cron is safe.
- OpenSpec change archived: `openspec/changes/archive/2026-10-23-add-multi-parking-lot`,
  capability `openspec/specs/parking-lots`.
- E2E suites send the header; `supabase/tests/rpc_test.sql` sets lot 1 at the
  top and switches per block.

## E2E (latest)

- `supabase/tests/e2e.sh`: curl-level flow (login → check-in → check-out →
  report → history) with `E2E…` plates; used by the `supabase-e2e` CI job and
  for post-deploy smoke tests.
- `test/integration/supabase_flow_test.dart`: same flow through the pure-Dart
  `supabase` client (dev_dependency). Skipped unless `SUPABASE_URL` and
  `SUPABASE_ANON_KEY` are set; the CI job exports them from `.env`.
- Both fail on: session not open, wrong lot, ticket without `TCK-`, report total
  below the charge, empty history.

## Admin audit (latest)

- `0031`: `audit_log` + `record_audit()` trigger (categories, tariffs, vehicles,
  monthly passes, settings, lots, lot_members). Updates store only the changed
  columns; `pin_hash` is stripped; `lot_id` comes from the row.
- `admin-users` writes explicit audit rows (service-role writes have no
  `auth.uid()`), including `pin_reset: true` without the PIN itself.
- Read model `list_audit_log(limit, start, end, table)` (platform admins) backs
  the Flutter `/audit` screen; `purge_audit_log(365)` runs in the cron.

## Observability (latest)

- `0030`: `client_error_reports` + `report_client_error` (bounded payload,
  actor from auth.uid(), admin read) + `purge_client_error_reports(30)` in the
  cron.
- Flutter: `ErrorReporter` (throttled/deduped, disabled in debug) with a
  Supabase sink, installed in `main.dart` for `FlutterError.onError` and
  `PlatformDispatcher.onError`.
- Functions: JSON log line per request; `docker compose logs functions`.
- Ops: `healthcheck.sh` (exit 1 on failure, `HEALTHCHECK_WEBHOOK` alerts) and
  `diagnostics.sh` (stuck sessions/shifts, backlog, client errors, sizes).

## Supabase Cloud (hosted) gotcha

- A fresh Cloud project reaches Auth (`/auth/v1/health` 200) but has **no
  parking schema**: queries return `PGRST205 Could not find the table` and
  login returns `invalid_credentials` (no kiosk user). Apply
  `supabase/migrations` with `sh supabase/apply-cloud.sh <session-db-url>` and
  create the admin with `sh supabase/create-cloud-operator.sh <url>
  <secret-key> admin <pin> admin`.
- The publishable key (`sb_publishable_...`) works as `apikey`; `/rest/v1/`
  answering "Secret API key required" with it is normal (admin-only root).
- Never put `sb_secret_...`/service_role or third-party keys (Groq, etc.) in
  the client or in `--dart-define`; only the publishable key ships.

## Local gateway port

- The local gateway port is `.env` `API_GW_HTTP_PORT` (currently **8017**),
  mirrored in `SUPABASE_PUBLIC_URL`, `API_EXTERNAL_URL` and `SITE_URL`. After
  changing it: `docker compose up -d --force-recreate api-gw auth`.
- `tool/run-android.sh` reads that port (or `SUPABASE_PORT`) and reverses it;
  Flutter gets `SUPABASE_URL=http://localhost:<port>`. e2e/healthcheck read
  `SUPABASE_PUBLIC_URL` from `.env`.
- Port 8000 is no longer bound in this environment.

## Dev environment running (2026-10-29)

- Backend: `docker compose up -d` from the repo root; all services healthy,
  gateway on <http://localhost:8017> (`API_GW_HTTP_PORT` in `.env`) and Studio
  loopback-only on <http://localhost:3000>;
  migrations `0001`-`0068` applied.
- Flutter web: `flutter run -d chrome --dart-define=SUPABASE_URL=http://localhost:8017
  --dart-define=SUPABASE_ANON_KEY=<ANON_KEY>` (log: `/tmp/opencode/flutter-web.log`).
- Android (Samsung S901E over wireless adb): `sh tool/run-android.sh` — it
  re-applies `adb reverse` and runs with `SUPABASE_URL=http://localhost:8017`.
  Install-only alternative: `flutter build apk --debug --dart-define=...` then
  `adb install -r ... && adb shell am start -n
  pro.devpaul.parking_management/.MainActivity`.
- Login: `admin` / `123456`. Dev data: lot 1 "Parqueadero" (categories + data)
  and lot 2 "Sede Norte" (member `norte2`, **no categories**: a new vehicle
  cannot be registered there until categories/tariffs are created).
- The apps use `localhost:8017`; if the phone shows "cannot reach the server",
  check `adb reverse --list` first (see below), not `ufw`.
- **2026-10-30 (resolved): the phone was not "broken Wi-Fi"**. Its DHCP lease
  moved from `192.168.0.2` to `192.168.0.8` and wireless debugging changed
  port, which silently killed the `adb reverse` tunnel the old APK depended on.
  Verified with ping/nc from the phone: Wi-Fi and `192.168.0.17:8017` work.
  The APK is now built with `SUPABASE_URL=http://192.168.0.17:8017` (LAN), so
  it no longer needs adb after install. `tool/run-android.sh` defaults to LAN;
  `ANDROID_MODE=localhost` keeps the reverse mode. `tool/android-doctor.sh`
  prints device/host/port state. Reconnect adb only to reinstall.
- **Gateway root / Studio (2026-11-05)**: opening `http://<lan-ip>:8017/` used
  to proxy Supabase Studio through the global basic-auth filter, so browsers
  asked for a username/password ("connection not private" is just HTTP on the
  LAN). The root route now redirects (307, `port_redirect: 8080`) to the app on
  the same host, with basic auth disabled; Studio is published only on
  `127.0.0.1:3000`. API routes
  (`/auth`, `/rest`, `/storage`, `/realtime`, `/functions`) are unchanged.
- **One-command demo (2026-11-03)**: `sh tool/dev-up.sh` starts compose +
  migrations, recreates the public host, starts Chrome dev (unless already
  running) and installs/launches the LAN APK on the first adb device.
  `ANDROID=0` skips the phone; `ANDROID_BUILD=1` rebuilds first. It prints the
  LAN web/API URLs and the login.
- **Evidence host**: `parking-evidence-web` is not a compose service; after a
  Docker/host restart recreate it with `sh tool/run-evidence-web.sh` (binds the
  LAN IP, since 127.0.0.1:8080 belongs to another project, `restart:
  unless-stopped`).
- **Phone over wireless adb** (the port changes on every reconnect; last
  seen 2026-11-05 at `192.168.0.2:34591`). The LAN APK does not need `adb
  reverse`; reinstall with `sh tool/dev-up.sh` / `ANDROID_BUILD=1`. If it drops
  again, `adb devices` first, then reconnect by IP:port.
- Chrome dev app is running with `APP_URL=http://192.168.0.17:8080`; the public
  bundle is served by Docker (restart `parking-evidence-web` after a public
  build). **Port 8080 on `127.0.0.1` belongs to another local project**
  (`xuper_flutter/tools/local_proxy.js`), so the container binds
  `192.168.0.17:8080:80`: use the LAN URL for evidence/policies, not
  `http://localhost:8080`. Recreate it with that bind after a Docker restart.

## Android over adb

- `tool/run-android.sh [serial]` re-applies `adb reverse tcp:8017 tcp:8017` and
  runs Flutter with `SUPABASE_URL=http://localhost:8017`. **Wireless adb
  reconnects on a new port and drops every reverse mapping** — the app then
  cannot reach the backend until the reverse is re-applied. No `ufw` rule is
  involved on that path; only a LAN URL needs `ufw allow 8017/tcp`.
- `adb shell curl -s -o /dev/null -w '%{http_code}' http://localhost:8017/rest/v1/`
  must answer `401` (reachable); `000` means the tunnel is missing.
- The wireless serial changes on every reconnect (`192.168.0.2:<port>`): read it
  from `adb devices` instead of hardcoding it. `adb exec-out screencap -p`
  works while the phone is unlocked; a black PNG means the screen is locked.
  Also verify with `dumpsys window | grep mFocusedApp` + the REST probe.

## Boot order (fresh installs)

- `main()` renders a branded splash while `auth.restore()` reads the Hive
  session and loads memberships; the real app replaces it when that resolves.
- `configureDependencies()` initializes `KeyValueStore` (Hive) **before**
  `_initSupabase`: the boot clears a stale cached session through Hive, which
  needs `Hive.init(path)` on mobile (web needs no path, so the bug only showed
  on a fresh Android install).
- Android over adb: `adb reverse tcp:8017 tcp:8017` + `SUPABASE_URL=
  http://localhost:8017`; no firewall/Wi-Fi involved. Both are documented in
  QUICKSTART and the environment guides.

## Space capacities and keys (0047)

- `parking_settings`: `car_capacity` (cars + pickups share the pool),
  `moto_capacity`, `key_capacity`; `0` = no limit. Trucks/buses are excluded by
  design. Editable in Ajustes.
- `parking_sessions.left_keys` (default false) travels through the check-in
  form, `check_in(p_left_keys)`, the queued payload (`left_keys`) and the
  replayer; `open_sessions_view` exposes it.
- `enforce_category_capacity()` keeps the per-category cap and adds group caps
  (category name sets are the contract for groups) and the keys cap, all under
  advisory locks per lot/group. Errors: `ParkingFullError`, `KeysFullError`.
- The check-in RPC signature gained a trailing `p_left_keys` default; the old
  8-argument overload must stay dropped (two overloads make calls ambiguous).
- `0049` makes active reservations count against the category and group
  capacities (walk-ins cannot take a held spot); the capacity trigger and
  `create_reservation` share the advisory locks and the same group name sets.
- `0054`/`0055` add out-of-service spaces: `parking_settings.car_out_of_service`
  / `moto_out_of_service` stay inside the configured capacity but are removed
  from the usable pool by `usable_capacity()` (`0` capacity = no limit, and it
  ignores the counter). The trigger, `create_reservation`, `capacity_snapshot`
  (`*_available`) and `slot_board` all use it; the board paints striped
  "Mantenimiento" cells that are not interactive.
- SQL test timezone gotcha: `supabase/tests/rpc_test.sql` sets
  `timezone = 'America/Bogota'` so `current_date` matches the business day.
  Without it the suite fails between 00:00 and 05:00 UTC (evening in Bogota).
- `0053` makes `fare_breakdown` the only money math (`calculate_fare` wraps it,
  `check_out_preview` returns its components). Never re-implement the fare in
  Dart: the settlement dialog and the board sheet render the server breakdown.
- `0052` adds `slot_board()` (capacities + sessions + holds, lot-scoped) and the
  home `SlotBoardCard`. Cells are **virtual capacity** cells, not bay numbers:
  sessions first, then holds, then free. Occupied cells carry plate + elapsed;
  reserved cells carry the hold expiry. A board failure falls back to an empty
  board so the dashboard keeps working. The detail sheet refreshes the clock
  every second and the preview every 60 s.
- `0057` fixes the notifications RLS policy: Realtime has no `x-lot-id`, so the
  old `current_lot_id()` raised `LotRequiredError` and the channel silently
  dropped events. Policies evaluated by Realtime/Storage must use membership
  helpers (`can_read_lot`, `can_read_evidence`), never the active-lot helper.
  Verified with `websockets` against `/realtime/v1/websocket`
  (`phx_join` → `postgres_changes` after a check-in).
- `0056` notifies **every active lot member** (including the actor) on
  check-in/check-out with `data.action`, `session_id`, `plate`, `actor_name`,
  `actor_role` and (exits) `amount_charged`; Realtime delivers it to each
  member. The shell composes the snackbar with l10n from the payload (not the
  Spanish server body) and skips it when `LocalActivity.owns(action, sessionId)`
  (the acting device remembers its write for 30 s). Operators now receive their
  own rows; the RLS test asserts they never read another user's.
- Cash closing shows the expected cash and a live difference, and a
  denomination counter (`CashCountSheet`, COP notes/coins) fills the counted
  amount; both the close and the admin adjust dialogs use it.
- Touch cabins get an on-screen alphanumeric keypad (`PlateKeypad`, opened
  from the plate field and the check-out search); it edits the shared
  controller, so validation/lookup/debounce run as if typed.
- Check-in loads one page of known vehicles (`listPage(limit: 200)`) and shows
  up to four prefix matches as `ActionChip`s once two characters are typed;
  the repository is injectable, and a failure just hides the suggestions.
- Hold release on the board: `SlotHold` has no id (the payload stays lean), so
  the admin action resolves the reservation through
  `ReservationRepository.listActive()` by plate and expiry (±60 s), then
  cancels it and reloads the dashboard. The repository is injected through
  `HomePage.reservations` (router uses `isRegistered` so router tests still
  work).
- Out-of-service invariants: never offer a spot that is out of service, and
  never treat "all spots out of service" as unlimited. The settings form
  rejects an out-of-service count above the configured capacity.
- UI/UX invariants: state is never colour-only (each cell has a label and a
  group icon), cells stay ≥ 44×48 dp, and the occupancy KPI paints its
  percentage as text next to the radial gauge.
- `0051` adds `reservations_active`/`reservations_expiring` (2 h) to
  `capacity_snapshot`; the capacity card shows "N reservas activas"/"N por
  vencer" and admins get a shortcut to `/reservations`.
- Check-in loads the active holds (injected `ReservationRepository`) and shows
  a banner for the typed plate with a cancellable hold; holds reload after a
  check-in or cancellation.
- `0050` adds `car_reserved`/`moto_reserved` to `capacity_snapshot()`; the
  capacity card renders them under the bar ("N reservados").
- `0048 capacity_snapshot()` returns `car_open/car_capacity`,
  `moto_open/moto_capacity`, `keys_open/key_capacity` for the home. The
  `CapacitySnapshot` entity + `CheckOutRepository.capacitySnapshot()` feed
  `DashboardLoaded.capacity`; `DashboardCubit` also loads the first 5 open
  sessions and resolves their plates through an optional `VehicleRepository`.
- Home layout: actions first; `_SummaryGrid` puts occupancy/capacity and
  today/shift in two equal-height columns from 720 px (one column on phones);
  management shortcuts are a two-column tile grid; cards share `_KpiIcon`.
- Home widgets: `CapacityCard` (bars, `0` = "no limit") and `InsideCard`
  (plates + elapsed + pass/photo hints; "See all" → `/check-out`, row tap →
  `/check-out?plate=`). `OccupancyCard` now counts only configured group
  spaces; from `Layout.homeSplit` (1000) the inside list moves to a 340 px
  side panel. Check-in disables a category when its whole group is full
  (`core/utils/vehicle_groups.dart`, same names as the SQL trigger).

## Receipt QR / check-out scanning

- `QrCode` generates the matrix for the *inner* square (size − 2×12) and paints
  it unscaled inside that padding; sizing it outside the padded canvas clipped
  the last modules. `test/core/widgets/qr_code_test.dart` renders the widget to
  a PNG and decodes it with the camera decoder, so a clipped QR fails CI.
- The QR payload is the **plate** (`Barcode.qrCode()` in `core/widgets/qr_code.dart`),
  printed on the **entry** receipt (screen, PDF via `pw.BarcodeWidget`, thermal
  via `GS ( k`) and captioned with `ReceiptLabels.scanHint`. Check-out receipts
  carry no QR: the car is already gone.
- `scanQrWithCamera` (`core/qr/qr_scan_page.dart`, `mobile_scanner`) is the
  phone path: a live preview with torch, one result pops the page (haptic).
  Web has no live scanner; the check-out page and the shell FAB fall back to
  `PlateImageCapture` + `QrDecoder` (file/photo).
- `QrDecoder` (`core/qr/qr_decoder.dart`, zxing2 + image, pure Dart) decodes the
  web capture; `plateFromQrPayload` accepts a bare plate or `?plate=`/`?p=` and
  rejects anything else (a random QR cannot start a check-out).
- Check-out: `resolvePlate` asks the server for the exact plate (limit 2, only a
  single match opens); `_startCheckout` moved from the tile to the page so the
  scan and a USB reader's `Enter` (`SearchField.onSubmitted`) reuse it.
- Check-in success opens `showReceipt` with the QR + Imprimir (no summary step)
  and restores plate focus when the dialog closes.
- Check-in category options append the group's remaining spaces
  (`categorySpotsLeft`, held spots subtracted, `categoryNoSpots` when zero);
  groups without a configured capacity stay plain.
- Check-in's "vehicles inside" is a local accordion (`_sessionsOpen`) with a
  count badge; rows expose the ticket (receipt + print) and "Mark exit"
  (`/check-out?scan=<plate>`; `onMarkExit` is injectable for tests).
- Open sessions now carry `photo_count` (the view already exposed it) so the
  check-out list can reprint an entry ticket: admins get a receipt icon per row
  that opens the QR ticket with Imprimir. Operators do not (security test).
  The row subtitle is a `Wrap` with the elapsed label ellipsized: the extra
  action narrowed the row enough to overflow at 400 px (regression test at that
  width).
- The shell FAB is the QR scanner (`_ScanQrFab`, hidden without capture/decoder):
  it navigates to `/check-out?scan=<plate>`, which resolves and opens the
  payment dialog. The old WhatsApp FAB (and its test) is gone; WhatsApp lives in
  `/contact`.
- The camera button only renders when the route injects `capture` + `qrDecoder`;
  the search field still works with a keyboard-wedge reader alone.

## Branding assets

- `assets/branding/logo.png` is the app mark; `tool/generate_branding.py`
  regenerates it plus the Android mipmaps, web icons/favicon and maskable
  variants (deterministic, Pillow). The login header uses the per-lot logo when
  `BrandingCubit.logoOrNull` has bytes, else this asset, else the parking icon.
- `web/manifest.json`/`index.html` use the asphalt background (`#0B0D10`);
  keep them in sync if the mark changes.

## Evidence uploads

- Storage evidence is **insert-only** from the client: the SELECT policy uses
  `can_read_evidence(name)`, which is true only after `check_in` inserts the
  `evidence_photos` row. `upsert: true` therefore fails (INSERT ... ON CONFLICT
  needs to read the row) with a misleading "permission" error.
- `isDuplicateUpload` treats storage `409`/`Duplicate` as success: a replay of
  the same queued entry already stored that exact path. Never swallow 403.
- Verified against the live stack: insert 200 → duplicate 409 → `check_in` with
  the photo path returns `photo_count: 1`.

## Latest verification (2026-10-28)

- `flutter test`: 993 passed (+1 live-stack integration skipped); `flutter
  analyze` 152 infos, all SDK `deprecated_member_use` (zero warnings/errors);
  `flutter build web --release` OK.
- `supabase/tests/run.sh` passed (migrations `0001`–`0067`); `e2e.sh` passed
  (login → check-in → check-out → report → history).
- `healthcheck.sh`: 0 failures (one warning for a dev shift left open >12 h).
- Batches this session: space board + settlement breakdown (0052/0053),
  out-of-service (0054/0055), plate keypad, hold release, cash counter, realtime
  notifications (0056/0057), physical map + editor (0058/0059), capacity=bays
  (0060/0061), records + exports (0062/0063), evidence video (0064), shareable
  evidence + plate-keyed public page + legal policy (0065), card debit/credit
  (0066), cash received/change (0067), 5-tab phone nav + drawer and the
  receipt print-sheet fix. Full list in `CHANGELOG.md`; specs in
  `docs/slot-board.md`.
- Hardware run found and fixed two boot bugs: Hive now initializes before the
  Supabase session cleanup, and evidence uploads are insert-only (see above).

## Deployment requirements (2026-10-28)

- `docs/deployment-requirements.md` is the canonical English list: shapes (edge
  VM / cloud VM / managed Supabase), 2 vCPU/4 GB/40 GB minimum and
  4/8/80–160 recommended (8/16/320+ multi-site), disk formula
  `vehicles/day × (photos + video% × video MB) × retention ÷ 1024`, Ubuntu
  24.04 + Docker 24/Compose v2, only 443 public (8000/5432/6543 loopback),
  WebSocket + ≥60 MB body limit, bandwidth ≥5 Mbps upload for video, offsite
  encrypted backups + restore drill, and the go-live checklist.
- Idle full stack ≈1.2 GB RAM (docker stats); plan 2–3× headroom. Studio/meta
  can be disabled in production; amd64 images only.

## Backlog / next moves

- `5.4` contract migration: drop the missing-header fallback once every client
  sends `x-lot-id`.
- Optional polish: per-lot receipt footer beyond settings, audit free-text
  search, configurable shifts; the lot switcher could later live in an app-bar
  menu instead of the home chip.
- Dev DB is intentionally minimal (see "Dev DB cleaned"): do not recreate the
  `NORTH` lot, `norte2`/audit users or test vehicles; clean `E2E*` rows after
  running the e2e suite. The public evidence container
  (`parking-evidence-web`, port 8080) must stay up for shared links in dev.

## ARC-02 (2026-12-15)

- Check-in/check-out/loyalty presentation no longer imports
  `domain/repositories` or `serviceLocator`: `PlateMemoryService`,
  `KnownPlates`, `CheckInHolds`, `CheckOutPreferences`, `DeskOptionsService`
  and `FiscalConfigLoader` in `application/`; the router injects them.
- `PlateImageCapture` moved to `plate_scanning/domain/ports/` (old file is a
  re-export); `LoyaltyChoice` moved to `loyalty/domain/entities/`.
  `knownViolations` has 18 entries left, all ARC-03.
- `FakeKeyValueStore` accepts `putError` for failure tests.

## ARC-03 (2026-12-15)

- All `lib/features/*/presentation` files are free of `domain/repositories`
  imports and `serviceLocator`; `test/architecture/layer_rules_test.dart`
  passes with an empty `knownViolations`.
- Shared `ActionResult<T>` in `core/state/action_result.dart`; vehicle history
  and monthly passes expose typed action methods on their cubits.
- `ReceiptPrinter`/`BluetoothPrinterScanner` moved to
  `receipt_printing/domain/ports/` (old repository file re-exports).
- `BrowserWebPushService` lives in notifications infrastructure.

## UI polish batch (2026-12-15)

- Theme: vibrant seed `#1D4ED8`, filled rounded inputs, flat white cards,
  hairline app bar, 72 dp navigation bar, filled `StatusChip` pills and tonal
  `EmptyState` icons (`core/theme/app_theme.dart`, `core/widgets/`).
- Restyled: login brand panel/form card, home primary actions + KpiIcon,
  sidebar brand mark; sidebar footer/nav scroll together below 560 dp height.
- Completed UI backlog: UI-02, UI-04, UI-09, UI-11, UI-13, UI-14, UI-15,
  UI-16, UI-17, UI-18, UI-20; then UI-03, UI-08 and UI-10. Added
  `PlateGate`, `KpiHeader`/`IconTile`, `core/utils/platform_hints.dart`,
  `settingsUnsavedChanges` / online-payment helper l10n keys; `PhotoStrip`
  accepts optional title/keys.

## UI polish pass 2 (2026-12-15)

- Home: `Greeting` avatar initials, tinted `OccupancyCard` hero, `IconTile`
  reused in home/shifts/dialogs; `ManagementShortcuts` card tiles.
- Check-in: form and open sessions inside cards; sticky submit bar with
  top border/shadow and 52 dp primary CTA; plate CTA heights aligned across
  login/PlateGate/check-in.
- Check-out: tinted plate badges in `SessionTile`, styled payment ChoiceChips,
  fare total/due inside a tonal container.
- Public pages: gradient `BookingHero`/`FeedbackHero`, circular tonal badges
  for booking success/cancel; `DialogHeader` uses `IconTile`.

## UI polish pass 3 (2026-12-15)

- Global `ChipThemeData` pill style; `MetricCard` gradient icon tile;
  settings logo preview gradient + `IconTile`; booking lookup/category/forecast
  and no-space cards polished; notification group count pills and rounded
  leading tiles; booking duration chips; feedback stars larger and CTA 52 dp;
  payment dialog uses `DialogHeader` + 52 dp confirm; receipt summary compact
  success badge.

## UI polish pass 4 (2026-12-15)

- Theme scaffold/app bar receive a subtle primary-tinted canvas; cards stay
  white. `EmptyState`/`ErrorState` use 80 dp gradient halo circles.
- `SidebarItem`/drawer tiles use `primaryContainer` selected pills; shift
  expected-cash hero uses a primary/secondary gradient.

## Payment sheet (UI-12, 2026-12-15)

- `showCheckoutDialog` chooses `showModalBottomSheet` below 600 dp (scrollable
  content + sticky Cancel/Cobrar bar, keyboard inset padding) and keeps
  `AlertDialog` on wider screens. Shared `_fields`/`_confirmButton` helpers;
  `checkout_confirm` key preserved. UI-12 closed in backlog.

## UI polish pass 5 (2026-12-15)

- `SplashPage`: full-bleed brand gradient, glow circles, elevated logo card,
  app title and contrast-aware spinner/loading text (dark mode uses
  primaryContainer/onPrimaryContainer).
- `LockScreen`: tonal gradient backdrop, elevated card, gradient lock badge and
  52 dp unlock button.

## UI polish pass 6 (2026-12-16)

- Preferences/contact rows use `IconTile`; contact header logo and evidence
  lot header use tonal gradient tiles with borders; waitlist join card uses
  the shared card surface plus icon header.

## UI polish pass 7 (2026-12-16)

- About: `_Hero` logo card shadow, developers avatar gradients, link rows and
  app card use `IconTile`.
- Feedback outcomes/notices use halo badges; language/theme bottom sheets mark
  the active option with a tonal pill.

## Settings card layout (2026-12-16)

- `settings_page.dart` now renders each form block in a `_sectionCard` with
  `SectionHeader`; `_onlineFields` stacks vertically below 380 dp. All
  settings tests (including 360 dp 1.6x scroll) pass.

## UI polish pass 9 (2026-12-16)

- BarrierCard header now uses an `IconTile` direction glyph with name/direction
  stacked; LprEventCard plate is a tonal badge; BookingFormCard title uses
  `IconTile`.

## Gate settings layout (2026-12-16)

- `GateSettingsPage` now groups mode, thresholds/steppers, category/user and
  camera directions into cards and uses a 52 dp save CTA.

## Operational sheets polish (2026-12-16)

- Barrier config/history sheets and manual-open dialog use `DialogHeader` and
  card groups; anomaly settings sheet splits switches vs threshold fields into
  cards; save CTAs are 52 dp.

## Devices/metrics polish (2026-12-16)

- Device cards show kind icon tiles; key/rename dialogs use `DialogHeader` and
  52 dp actions; events sheet gets a header and icon rows.
- `MetricCard` primary tone uses a tonal gradient and accent border.

## Evidence/receipts polish (2026-12-16)

- PublicEvidence/VehicleHistory plates use tonal badges; video and printer
  rows use `IconTile`; ReceiptPrintSheet uses `DialogHeader` and 52 dp print
  CTA.

## Users/vehicles polish (2026-12-16)

- Users list renders card rows with tonal rounded initials tiles; reset-PIN
  dialog uses DialogHeader/52 dp save. Vehicles list uses IconTile leading.

## Monthly passes/payment polish (2026-12-16)

- Monthly pass and pending payment rows wrapped in compact cards with shared
  count pill; Policy legal page logo tile gradient; online pay panel header
  IconTile.

## Dialog polish (2026-12-17)

- `ConfirmDialog`, category `NameDialog` and `LotMembersDialog` use
  `DialogHeader`; name save is 52 dp, members rows have person icon tiles.

## LPR/anomaly/diagnostics polish (2026-12-17)

- LprConfirmDialog and AnomalyResolveDialog use DialogHeader + 52 dp primary
  actions; Diagnostics WhatsApp/error rows use rounded tonal icons.

## Diagnostics/pay-online polish (2026-12-17)

- Diagnostics health banner is a tonal gradient hero with icon badge; public
  pay-online panel card gets a tonal surface and 52 dp CTA.

## Reports polish (2026-12-17)

- RevenueByDayChart uses a bordered Radius.md card with subtle shadow;
  HourlyTrafficChart peak row uses a tonal icon tile.

## Vehicle history notes polish (2026-12-17)

- HistoryNotesCard uses tonal gradient, primary accent border and a note icon.

## Logout dialog polish (2026-12-17)

- Pending-sync logout confirmation uses DialogHeader and 52 dp confirm.

## Review of Claude's batch (2026-12-23)

- Reviewed commits 4007dd4..6e2da76 (WhatsApp dial code, low feedback alert,
  booking estimate, timezone editor, LPR p95/Retry-After, CI fixes, GoTrue
  metadata second write, web PBKDF2 slices). All 2392 Flutter tests pass,
  analyze 0/0.
- Found and fixed an estimate race: `load()` now bumps `_estimateRequest` so
  stale estimate responses are ignored; estimate card got tonal styling.
