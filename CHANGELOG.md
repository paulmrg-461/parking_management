# Changelog

All notable changes to this project are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project aims at [Semantic Versioning](https://semver.org) once it
publishes its first release. **The project is pre-1.0: there are no tagged
releases yet; everything below is unreleased work on `feature/supabase`.**

## [Unreleased] — 2026-12-22 (booking estimate, time zone, alerts)

### Fixed
- **Barrier same-second commands (`EDG-05`)**: the device gateway bumps a
  command's signed `issued_at` when it would collide with the device's
  high-water mark, drops commands whose bumped timestamp passes `expires_at`,
  and documents the behavior in `docs/barrier-control.md`.

### Added
- **Public evidence phases (`SEC-08`)**: `public-evidence` returns a tolerant
  `phase` (`entry` default / `exit`), `EvidenceMedia` carries `EvidencePhase`,
  and the public page groups photos under entry/exit headings when both exist.

### Added
- **Platform-only error code**: `require_platform_admin()` now raises
  `PlatformAdminRequiredError` (`0173`), mapped to a specific localized
  message (`SEC-05`).
- **Isolated second compose stack**: container names use `CONTAINER_PREFIX`
  (default `supabase`), Studio port is overridable, and the realtime network
  alias keeps Envoy/Kong addressing stable (`OPS-01`).

### Fixed
- **Public booking estimate race**: `PublicBookingCubit.load` now invalidates
  in-flight estimate requests, so a slow response from the previous
  availability cannot reappear after a reload; the estimate itself renders in
  a tonal card with an `IconTile`.

### Added
- **Price estimate in the public booking form** (`0170`, SEC-09): choosing a
  vehicle and a duration shows what the stay would cost if it started now,
  with night/daily tariffs and dynamic pricing. A failed call hides it and
  never blocks the booking.
- **Business time zone in Ajustes** (`0171`, I18N-03): lot admins pick the
  zone (their country's first). The server rejects unknown names
  (`InvalidTimezoneError`) and the change asks for confirmation.
- **Low-rating alert** (`0169`): a survey answer of 1 to 3 stars notifies the
  admins of that lot and opens the satisfaction report.

### Fixed
- **WhatsApp messages without a dial code** (`0168`, I18N-01): reservation,
  reminder, cancellation and waitlist messages were queued with the national
  number, which Meta cannot deliver. A trigger on `whatsapp_messages` adds the
  lot's dial code for every producer; the per-recipient ceiling now counts
  both forms as one number.
- **Hidden settings conflicts**: country, online payment and pass renewal
  fields had no entry in the conflict catalog, so the resolution dialog
  dropped them silently.
- **Notification labels**: waitlist, cash anomaly, invoicing, device and bay
  alerts showed the generic "Aviso"; the filter listed "Lista de espera"
  twice, each matching half of the events.
- **Roles and lots of new accounts** (`0172`): GoTrue writes `app_metadata`
  after inserting the user, so on a fresh install the first admin was neither
  platform admin nor lot admin, and a user created for another lot also got
  into lot 1. `supabase/tests/bootstrap_admin.sh` checks it with a real GoTrue.
- **Web login no longer freezes** (SEC-14): the browser has no isolates, so the
  offline PIN hash ran in one block; it now works in 12 ms slices with the same
  output and cost.
- **CI reaches the tests again**: `flutter analyze` failed on SDK deprecation
  infos before any test ran; only errors and warnings are fatal now. CI also
  runs on `develop`.
- **LPR edge**: the heartbeat reports the measured detector p95 (EDG-02) and
  `Retry-After` is honoured as an HTTP date too (EDG-03).
- CI pins PlatformIO 6.2.0 (OPS-07).

## [Unreleased] — 2026-12-09 (security and reliability hardening)

### Security
- **Staff CORS allowlist and Web Push keys reach the functions container**:
  `ALLOWED_ORIGINS` and `VAPID_*` are forwarded by compose and documented
  (empty `ALLOWED_ORIGINS` keeps `*` with a warning).
- **Offline unlock attempts survive restarts**: a wrong PIN on the lock screen
  increments a counter stored with the PBKDF2 verifier and erases it after five
  failures, so offline brute force is bounded across app restarts.

### Changed
- **Home holds go through a cubit**: `SpotHoldsCubit` releases the reservation
  behind a hold on the space board; home presentation no longer imports
  `ReservationRepository` (ARC-01).
- **Check-in and check-out presentation use cases**: `PlateMemoryService`,
  `KnownPlates`, `CheckInHolds`, `CheckOutPreferences`, `DeskOptionsService`
  and `FiscalConfigLoader` replace repository and `serviceLocator` lookups in
  check-in, check-out and loyalty presentation; evidence opens through an
  injected launcher and `PlateImageCapture`/`LoyaltyChoice` live in
  `domain/ports` and `domain/entities` (ARC-02).
- **Presentation no longer imports repositories or `serviceLocator`**: every
  feature now goes through application use cases/cubits (evidence loader,
  feedback/evidence link resolvers, vehicle-history actions, monthly-pass
  actions, notifications web push, LPR gate cubits, receipt printing adapters,
  spot map summary); `knownViolations` in the architecture guard is empty
  (ARC-03).
- **UI refresh**: vivid M3 palette with filled rounded inputs, flat white cards
  and a hairline app bar; gradient primary actions and tinted icon tiles on the
  home dashboard; richer login brand panel and elevated form card; filled
  status pills; tonal empty-state icons; branded sidebar mark; scrollable
  sidebar footer on short windows (UI-20); 48 dp search actions (UI-02);
  shared `PlateGate` (UI-04); exit-photo thumbnails with 48 dp remove
  (UI-11); "N libres" bay group headers (UI-18); online-payment helper text
  (UI-13); reactive unsaved-changes indicator (UI-14); shift-history empty
  CTAs (UI-15); centralized layout/icon tokens (UI-09, UI-16) and UI-kit
  dense-row docs (UI-17); shared `KpiHeader`/`IconTile` in core widgets
  (UI-08), long-stay warning drawn inside `SpotCellView` (UI-10) and a single
  keyboard-first/Enter contract for plate and search fields (UI-03).
- **Second UI pass**: greeting avatar, tinted occupancy hero card, plate badges
  on check-out rows, highlighted fare totals, styled payment chips, elevated
  check-in form/sessions and submit bar, gradient public booking/feedback
  heroes with success/cancel badges, and gradient `DialogHeader`/`IconTile`
  accents.
- **Third UI pass**: shared pill `chipTheme` across filters/choices,
  gradient `MetricCard` icon tiles, polished public booking categories,
  duration chips, forecast/lookup/no-space cards, notification tiles and
  bottom navigation count pills; check-out settlement gets a dialog header
  and 52 dp primary action, receipt summaries get a compact success badge.
- **Fourth UI pass**: soft primary-tinted canvas behind white cards, larger
  halo empty/error illustrations, selected sidebar/drawer pills with tonal
  gradients and a gradient expected-cash hero in the open shift.
- **Phone settlement bottom sheet**: below 600 dp the check-out payment flow
  opens as a scrollable modal bottom sheet with a sticky Cancel / `Cobrar $X`
  bar; wider screens keep the centered dialog (UI-12).
- **Fifth UI pass**: branded gradient splash with elevated logo card and
  loading state; idle-lock screen gets a tonal gradient backdrop, elevated
  card, gradient lock badge and 52 dp unlock CTA.
- **Sixth UI pass**: `IconTile` leading icons in preferences and contact rows,
  gradient logo/brand tiles in contact and evidence headers, and a clearer
  waitlist card header with card surface consistency.
- **Seventh UI pass**: About page links/app icon/developer avatars use tonal
  tiles and the hero logo gets elevation; feedback outcomes/notices use halo
  badges; language and theme sheets highlight the active row.
- **Settings section cards**: identity, emergency, spaces, evidence, messaging,
  online payments, pass renewal, preferences and legal blocks now render as
  individual cards with headers; the online grace/min fields stack on narrow
  widths.
- **Gate/booking polish**: barrier cards use a tonal direction icon tile,
  LPR event cards wrap the plate in a tonal badge (tertiary when blocked) and
  the booking form title uses `IconTile`.
- **Gate settings cards**: mode, confidence thresholds/steppers, category/user
  assignment and camera directions now live in separate cards, with a full
  width 52 dp save button.
- **Barrier/anomaly sheets**: barrier config groups rules and timing steppers
  into cards with `DialogHeader` and 52 dp save; barrier history and manual-open
  dialog use `DialogHeader`/`IconTile`; anomaly thresholds group switches and
  numeric fields into cards with a 52 dp save CTA.
- **Devices and metrics**: device cards use kind `IconTile` tiles, key/rename
  dialogs use `DialogHeader` with 52 dp actions, event history sheet gets a
  header/icon rows; primary `MetricCard`s get a subtle tonal gradient and
  accent border across dashboards/reports.
- **Evidence/receipt polish**: public evidence and vehicle history plates get
  tonal badges, video/print rows use `IconTile`; the receipt print sheet gets
  `DialogHeader` and a 52 dp system-print CTA.
- **Users/vehicles lists**: user rows are cards with tonal rounded initials
  tiles and the reset-PIN dialog uses `DialogHeader` + 52 dp save; vehicle rows
  use `IconTile` leading icons.
- **Monthly passes/payments**: pending payment and pass rows are cards with
  tonal icon tile/count pill; public policies logo tile uses gradient; online
  pay panel header uses `IconTile`.
- **Confirmation/name/member dialogs**: `ConfirmDialog`, `NameDialog` and
  `LotMembersDialog` use the shared `DialogHeader`; name dialog save is 52 dp
  and member rows show a person `IconTile`.
- **LPR/anomaly/diagnostics polish**: LPR confirm and anomaly resolve dialogs
  use `DialogHeader` with 52 dp primary actions; diagnostics WhatsApp/error
  rows use rounded tonal icon tiles.
- **Diagnostics/pay-online polish**: diagnostics health banner uses a tonal
  gradient hero with icon badge; the public pay-online card uses a tonal
  gradient surface and 52 dp CTA.
- **Reports polish**: revenue-by-day chart sits on an elevated bordered card;
  hourly traffic peak row uses a tonal icon tile.
- **Vehicle history notes**: notes card gets a tonal gradient surface, accent
  border and sticky-note icon header.
- **Logout pending-sync dialog**: uses `DialogHeader` and a 52 dp confirm CTA.
### Changed
- **Stricter lints**: `cancel_subscriptions`, `close_sinks` and
  `discarded_futures` are enabled; fire-and-forget UI effects are explicit
  `unawaited(...)` and stream controllers/subscriptions are closed.
- **Architecture guard test**: `test/architecture/layer_rules_test.dart`
  enforces the dependency rule; the 44 remaining violations are tracked in
  `knownViolations` with their ARC-01/02/03 task.

### Security
- **Hive boxes are encrypted at rest**: the outbox (plates and amounts),
  cached sessions, vehicles, passes, settings and notifications use
  `HiveAesCipher` with a key in the platform secret store; existing plain boxes
  migrate in place without losing entries. A wrong key fails closed instead of
  recreating an empty box; an insecure web origin falls back to plain boxes
  and logs it.
- **A retried "open shift" no longer fails**: `open_shift` takes an
  idempotency key like the other shift writers, so a lost response returns the
  shift that was opened instead of `ShiftAlreadyOpenError`; the cubit reuses
  the key per attempt.
- **Monthly-pass mutations are single-flight**: a double tap on create,
  update, renew or delete now runs once (the in-progress guard moved into the
  shared submit helper).

- **Function lockdown** (`0149`): every `SECURITY DEFINER` function in `public`
  is closed to `anon` except a 29-entry allowlist; internal jobs/purges and
  idempotency helpers run only as `postgres`/`service_role`; default
  privileges are closed, so new functions need an explicit grant. A SQL test
  fails on any anon-executable definer outside the allowlist.
- Sign-up can no longer rebind an existing username (`0142`,
  `UsernameTakenError`); `DISABLE_SIGNUP=true` by default and
  `check-secrets.sh` fails when it is off.
- Per-account PIN lockout hook (`0143`, 5 failures / 15 min); Envoy overwrites
  `X-Forwarded-For` (`ENVOY_XFF_TRUSTED_HOPS`, set 1 behind a proxy).
- Vehicles and `vehicle_history` are lot-scoped for non-admins (`0144`).
- WhatsApp enqueue: template allowlist and per-user/per-recipient limits
  (`0146`); public booking per-phone and per-category limits (`0147`).
- Public evidence by random per-session token (`0148`, `/evidence?t=`), with
  per-IP rate limit in `public-evidence`; legacy id+plate path kept.
- Wompi: required signed properties and 10-minute timestamp window; VOIDED
  only for the paying transaction, second approval recorded in
  `payment_duplicate_charges` and notified to admins, atomic first approval
  (`0150`).
- `admin-users`: role validation, required `lot_id`, lot check on PIN reset;
  service-key checks fail closed; staff CORS allowlist (`ALLOWED_ORIGINS`).
- `migrate.sh` revokes `supabase_admin` from `postgres` after migrating; the
  functions container no longer gets `SUPABASE_DB_URL`.

### Changed
- **Shared UI building blocks**: `ErrorBanner` replaces the booking and
  feedback copies, `ErrorState.compact` replaces the bespoke occupancy failure,
  and `CopyableCode` is the one large-code-with-copy widget (booking
  confirmation uses it). No visual change.
- **Coverage ratchet raised**: floors to 80 global, 63 domain and 51
  infrastructure (measured 80.2 / 63.8 / 51.2).

- **Platform admin vs lot admin** (`0153`–`0156`): `users.is_platform_admin`
  grants install-wide rights (lots, diagnostics, error reports, firmware,
  cross-lot reports and vehicle history); a lot admin only administers lots
  where `lot_members.role = 'admin'`. Existing `role='admin'` users are
  migrated to platform admins. `users.role` no longer grants anything.
  Audit log and WhatsApp lists are lot-filtered for lot admins. Deploy the
  migrations before the app; platform admins must sign in again to see
  `/lots` and `/diagnostics`.
- **Vehicle blacklist is platform-only** (`0158`): vehicles are global, so
  `update_vehicle_flags(p_blacklisted)` needs `require_platform_admin()`; notes
  and owner fields stay open to lot staff. A guard trigger refuses any direct
  PostgREST change of `vehicles.is_blacklisted` (UPDATE or INSERT). The app
  shows the block/unblock action to platform admins only.
- **The app follows the role in the active lot**: `EffectiveRoleCubit`
  (platform admin = admin everywhere, else the `lot_members.role` from
  `my_lots`) drives the route guards, the shell destinations and the
  role-gated widgets; switching lot re-runs the redirect and leaves admin-only
  routes. The role is cached with the lot selection per user for an offline
  cold start; before the lots load the UI is the operator one.
- **Country and currency per lot** (`0161`, `0162`): country `CO`/`US`/`BR`
  and currency `COP`/`USD`/`BRL` (`R$ 1.234,56`); the currency is locked
  once the lot has monetary history (`CurrencyLockedError`); Wompi and DIAN
  invoicing only for Colombia/COP; phone and plate rules follow the country.
- Platform admins see every active lot in the lot switcher and can work in
  lots they are not a member of (`0160`).
- Public feedback links use the per-session token (`/feedback?t=`, `0157`);
  the id+plate path stays for printed receipts.
- Outbox entries without an owner (pre-2026-12-09) go to dead letter
  (`LegacyOwnerUnknown`); the sheet has a Retry action.
- CI: `permissions: contents: read`, actions pinned by SHA, Flutter
  3.51.0-0.1.pre, new `edge-lpr` and `device-core` jobs.

### Fixed
- **A currency change reset every money threshold**: the cash-anomaly
  `shortage_min_amount`/`adjustment_min_amount` kept their COP values after a
  switch to USD or BRL, so the shortage rule went silent; a trigger now
  restores the new unit's defaults.
- Outbox: no hot retry loop on past due dates, rerun when flushed mid-drain,
  FIFO per aggregate, entries scoped to the user who queued them; logout warns
  about pending changes.
- Lock screen: silent PIN check (no redirect to `/login`), offline unlock via
  a local PBKDF2 verifier, user reset on session change; offline logout always
  signs out; push token unregistered on logout and started after restore;
  deep links survive login (`?from=`).
- Idempotency keys for cash movements, shift close/adjust, desk merchant
  validations and pass payments (`0151`, `0152`); double-submit guards in the
  check-in, check-out and shift cubits.
- `BuildContext` across async gaps, UTC `taken_at`, barrier save order and poll
  overlap, Storage upload timeout, damage-comparison port.
- LPR edge: real `--config` run loop with `sd_notify`, retryable 401/403/429,
  bounded backoff, total VLM parsing, threaded capture, wall-clock outbox,
  fallback boxes not tracked, seq adoption guards, redacted logging, hardened
  unit.
- Device core: no NVS write per request, fail-closed storage errors, monotonic
  `adopt()`, barrier command verifier (Ed25519 port, replay high-water,
  `max_open_s`, test key refused in release).

## [Unreleased] — 2026-11 (app reliability and operator UX)

### Security
- **Vehicle details are lot-scoped**: `update_vehicle_details` replaces the
  direct `UPDATE` on the global `vehicles` table (grant and policy removed), so
  a lot admin edits only a vehicle their lot served and the optimistic version
  check stays inside the RPC.
- **Branding writes without the lot header**: Storage does not forward
  `x-lot-id`, so `can_manage_branding(name)` now decides from `lot_members` and
  the object name; lot admins can upload their own logo and cover again.
- **No transient default-lot membership**: a user created for lot N joins only
  lot N (`app_metadata.initial_lot_id`), instead of lot 1 and a later delete.

### Fixed
- `deno check` for `push-dispatch` (the PEM bytes are now an
  `ArrayBuffer`-backed array); `tool/run-android.sh` runs `flutter pub get`
  first, which avoids the stale `GeneratedPluginRegistrant` that broke the
  release APK.

### Added
- **Shared firmware core** (`edge/common/device_core`): the retry backoff and
  the gateway request sequence (`seq = (boot << 32) | n`, boot persisted and
  incremented before the first send, `adopt()` after a replay rejection) behind
  three ports (`Clock`, `Storage`, `Rng`). Tested on the host with PlatformIO
  (`pio test -e native`, 13 cases, warnings as errors).
- **Bay sensor UI**: the board paints an advisory dot on every mapped bay
  (free/occupied/stale/fault, tooltip and semantic label), a discrepancy card
  lists and dismisses the bays where the sensor disagrees with the system, the
  bay editor maps/unmaps channels and tunes the threshold, and admins get the
  debounce/staleness/alert limits from `/spots`. The sensor layer has its own
  `BayOccupancyCubit`, so it stays live-only (never cached) and a read failure
  never blanks the dashboard. `NumberStepper` is now shared with the barrier
  settings sheet.
- **LPR edge runs end to end without the production engines**: `edge/lpr`
  gained `vlm.py` (detector and OCR over an OpenAI-compatible vision model),
  a still source and `python -m lpr_edge`. A `qwen2.5vl:7b` server read a plate,
  the service posted three reads and the gateway voted a pending event with its
  snapshot. Documented in the edge README.

### Fixed
- **LPR snapshots were cut from the wrong coordinates**: the detector sees the
  ROI crop but the snapshot used the same box on the full frame. Boxes are now
  mapped out of the ROI (`Sampler.crop_with_origin`, `Box.translate`).
- **Live AI eval could never reach a provider**: the `eval:live`,
  `eval:record` and `eval:damage` tasks ran without `--allow-net`, so every
  model call failed instantly as `AiTimeoutError`. The tasks now allow
  network. The eval also accepts a tool-name `call_id` when it is
  unambiguous (one call, or several identical calls) and the prompt tells the
  model to copy the `tool_use` id exactly, which unblocks smaller local
  models without weakening the source check.
- **Device registration failed on the real stack**: `register_lot_device` and
  `rotate_lot_device_key` were created with `search_path = public`, but
  Supabase installs pgcrypto in `extensions`, so the first call raised
  `function gen_random_bytes(integer) does not exist` (the SQL suite only saw
  a database where it resolved). `0130` widens both search paths and a
  regression block asserts it. The SQL bootstrap now installs pgcrypto in
  `extensions` before the migrations, like the Supabase image, so the suite
  can catch this class of bug from now on, and it revokes the image's default
  grants on new objects so the privilege tests run under the same rules as
  the compose stack (they now pass against both databases).
- **Settings** no longer shows a bare spinner while loading or a plain text
  with no way out when the load fails: it paints a skeleton and an
  `ErrorState` with **Reintentar**. The vehicle history lookup also paints a
  skeleton instead of a spinner.
- Settings overflowed on a 360 dp phone with large text: the currency
  selector and the logo card (image, text and **Elegir logo** in one row).
  Every form dropdown now sets `isExpanded` (check-in, passes, reservations,
  bays, tariffs, users, vehicles, waitlist) so long labels ellipsize instead
  of overflowing.
- **Pass income leaked across lots**: `report_revenue` summed monthly-pass
  payments of every lot (`pass_revenue` and `pass_by_payment`) inside a
  `security definer` function, so a lot admin saw other lots' pass income in
  their own report. `0108` scopes both reads to the active lot; the SQL suite
  asserts it with two lots. `report_revenue_all` stays cross-lot on purpose.
- The SQL suite no longer fails on CI's database: Supabase's default
  privileges give `anon` ALL on new public tables, so RLS (not a privilege
  error) hides the reservation rows; the assertion now accepts either.
- `public-evidence` and `evidence-archive` Edge Functions were ignored by
  `supabase/.gitignore` and not in git; they are tracked now.
- **Web deep links were lost**: the bootstrap splash pushed its own route to
  the browser history before the router existed, so `/reserve?lot=1`,
  `/policies?lot=1` and the receipt `/evidence?…` links all landed on
  `/login`. `main()` now captures the browser URL (`initialRouteFrom`) before
  the first frame and hands it to the router; mobile still starts home.
- Exported PDFs no longer contain a missing glyph where the report/records
  date range used an em dash: the built-in Helvetica font has no em/en dash,
  so PDFs now use `Formatters.pdfDateRange` (ASCII hyphen). On-screen labels
  keep the typographic dash.
- Reports: the variation line ("vs previous period") now wraps on narrow
  screens instead of overflowing its summary card.
- Capacity rows (home capacity card) no longer overflow with large
  accessibility text: the label clamps to two lines and the counter is
  flexible and ellipsized.
- Device preferences (auto-lock, language, appearance, sidebar state) were lost
  on a cold start: `HiveKeyValueStore.get` is synchronous and only reads open
  boxes, and the `preferences` box was opened only on the first `put`. `init()`
  now opens it, so auto-lock stays at the chosen value across app restarts.
- Opening the API gateway root (`http://<lan-ip>:8017/`) no longer triggers a
  Supabase Studio basic-auth prompt: it redirects (307) to the app on port 8080
  of the same host, and Studio is published only on `127.0.0.1:3000`. API
  routes are unchanged. (HTTP on the LAN still shows "not private"; production
  uses HTTPS.)
- Shift close reads counted cash in the site currency (USD no longer stored as cents).
- Outbox retries after network/server failures (15s→30s→60s) instead of
  stalling or dead-lettering; drains right after enqueue.
- PostgREST 5xx, serialization/deadlock/timeout and `PGRST303` are retryable
  or auth failures; a GoTrue sign-out surfaces the expired-session banner.
- Offline settings edits replay into the lot they were made for; dashboard and
  branding drop stale results after a lot switch.
- Receipts carry cash received/change/card type; open sessions carry plate,
  photo count and left keys (no full vehicles download).
- Pass/reservation success survives a failed list refresh; queued check-out
  receipts show the real plate and entry time; evidence names are deterministic.
- Lost ticket charges `lost_ticket_amount` and disables the monthly-pass method.
- Android release build: R8 keep rules for the optional ML Kit scripts.

### Added
- **Bay sensor Flutter data layer**: occupancy/reading/mismatch, sensor and
  settings entities, the commands, the repository and Supabase data source
  and the editor cubit (mapped/unmapped split, map/unmap/threshold with
  submissions), plus the DI module. 16 tests; the dashboard overlay and the
  editor UI are next.
- **Bay sensor gateway routes**: `/v1/bays/config`, `/v1/bays/report` (16 KiB,
  channels and `full` only) and `/v1/bays/firmware[/:version/image]` for
  kind `sensor_hub`, with the usual kind checks and error passthrough. The
  live E2E registers a hub, reads its config, reports two channels and sees
  both unmapped sensors through `list_bay_sensors`.
- **Bay sensors backend (`0139`-`0141`)**: per-lot settings and effective
  state, sensors mapped to bays (one per hub channel, audited, same-lot
  checks), the ingest RPCs that apply reports in order and debounce at read
  time, health (unmapped/never seen/stale/fault/flapping), mismatch detection
  with grace, cooldown, auto-resolve and unreliable-sensor resolution,
  member/admin alerts, the board read (`bay_occupancy`), the admin mapping,
  threshold and settings RPCs, mismatch dismissal and the retention job.
  Sensors never change capacity, sessions or check-in. Jobs wired into both
  schedulers; SQL suite green over `0001`-`0141`.
- **Barrier page (`/barrier`)**: status and direction per barrier, an
  offline hint, the reason-required manual open (3..200 chars) with a
  live-region tracking banner (queued → executed / failed), the command
  history sheet and the admin configuration sheet (direction, check-in and
  paid-exit rules, pass opt-in with the spoofing warning, pulse/max-open/
  close-delay/TTL). Operators reach it from the drawer; barrier alerts open
  it. New ES/EN strings and error codes. 1981 Flutter tests.
- **Barrier issuing and manual open (`0137`-`0138`)**: check-in, paid-exit
  and recognised-pass events open the paired barrier through one issuing
  function that de-duplicates an in-flight command and records an expired one
  (with an alert) when the barrier is offline; the `always` rule opens the
  single enabled barrier on any session open/close, and an online-payments
  hook reuses the paid-exit pairing. The triggers are wrapped so they never
  fail the business transaction. Operators get `list_barriers` (config and
  in-flight command), a reason-required manual open with offline/busy/rate
  limits and admin alerts, command lookup/history; platform admins release
  firmware with SHA/version validation. The live E2E drives heartbeat,
  config, manual open, signed poll and ack end to end.
- **Signed barrier commands**: Ed25519 signing in the gateway (`signing.ts`)
  over the versioned canonical message (including `hold_ms` and
  `max_open_s`), with the key only in the functions environment and a
  fail-closed 503 when it is missing. The gateway gained the barrier routes
  (config, long-poll next, ack, events, firmware manifest and image), the
  shared TS/C++ test vector and the generation script; the live E2E now
  registers a barrier, configures it and polls a signed-command endpoint.
  `BARRIER_COMMAND_SIGNING_KEY` is wired into compose and the env examples.
- **Barrier commands and device RPCs (`0136`)**: the command queue (nonce,
  short TTL, delivery counter) and device events, with service-role delivery
  (oldest first, at most three deliveries five seconds apart, expired ones
  skipped), idempotent acknowledgements (`opened`/`refused`), idempotent
  device events, fault alerts to admins deduped per device/event/minute,
  failed-command alerts to every member, the firmware manifest, and the
  expiry/purge jobs wired into both schedulers. Nothing issues commands yet:
  signing and the triggers are the next slice.
- **Barrier configuration (`0135`)**: per-barrier direction, paired LPR
  camera, which events may open it and the firmware timings, with a trigger
  that only accepts a same-lot camera, an audit trail, admin-only writes and
  member reads through `list_barriers()`. The shared `device_firmware` table
  and the private `firmware` bucket land with it. Commands, signing and the
  device routes are the next slice, so nothing opens a barrier yet.
- **Gate snapshot thumbnail**: a pending read with a snapshot shows the image
  in its card (loaded through the repository, so the Storage membership policy
  decides), with a "no image" placeholder when it is missing or denied. The
  route passes the loader; tests cover the image, the placeholder and the
  no-snapshot case.
- **LPR edge service core** (`edge/lpr/`, `pytest`): strict configuration
  (unknown keys, HTTPS, `0600` secrets, engine hashes), plate post-processing
  with the positional confusable fold, the IoU tracker and read schedule, the
  durable SQLite outbox (`client_ref` before the first send, expiry and cap,
  crash-safe) and the gateway client (boot-counter sequence, replay/skew
  retries, bounded backoff, TLS always verified). 31 hardware-free tests; the
  capture/detector/OCR adapters and the entry point are the next slice.
- **LPR edge loop and tools**: sampler (idle/active cadence, motion gate, ROI,
  stale frames), reconnecting capture wrapper, detector/OCR ports with
  fixture fakes, heartbeat/watchdog, the frame → track → read → outbox →
  gateway loop with snapshot upload, and a localhost fake gateway used by
  three HTTP integration tests (decision + snapshot, replay, outage). The
  systemd unit, env example and `tools/export_models.sh` are included.
- **Gate settings (`/gate-settings`, admin)**: mode assist/auto with the
  spoofing confirmation, the two confidence sliders, the votes/window/cooldown
  steppers, the default category and system-operator pickers and each
  camera's direction. Saves answer with the stored settings; the page creates
  its three cubits so the router stays light. New strings in ES/EN.
- **Gate inbox (`/gate`)**: the LPR feature now has its entity, repository,
  Supabase data source, a polling cubit (single-flight confirm/dismiss,
  timer cancelled on close) and a four-state page with skeleton cards, plate
  correction, an offline guard and the unpaid-exit shortcut to check-out.
  Alerts route to the gate, the destination lives in the drawer and the
  confirmation falls back to the lot's default category for unknown plates
  (`0134`). New error codes and ES/EN messages included.
- **LPR gateway routes and snapshot janitor**: the device gateway gained a
  suffix route matcher and three camera-only routes — `GET /v1/lpr/config`,
  `POST /v1/lpr/reads` (the `Idempotency-Key` must equal `client_ref`, 4 KiB
  cap) and `PUT /v1/lpr/events/:id/snapshot` (JPEG magic, 256 KiB, the path
  is derived from the authenticated device, a refused attach deletes the
  uploaded object and a Storage 409 means already attached). Every route
  consumes the device sequence. `evidence-archive` now purges aged LPR events
  through `purge_lpr_events` and deletes only the orphan snapshot paths.
  The device E2E drives the whole path (config, three reads, event, JPEG
  upload, attach) against the live stack.
- **LPR operator inbox and jobs** (`0133`): `list_lpr_events` filters by
  status with the device name; `confirm_lpr_entry` checks in as the signed-in
  operator (deterministic idempotency key, corrected plate normalized,
  snapshot attached as evidence) and a double confirmation replays the same
  session; `dismiss_lpr_event` stores an optional note. `expire_lpr_events`
  ages out pending reads and confirms unpaid exits whose session the desk
  closed; `purge_lpr_events` deletes old reads/events and returns the orphan
  snapshot paths. The expiry job runs from `jobs.sh` and the host cron.
- **LPR ingest** (`0132`): cameras post plate reads to
  `device_ingest_lpr_read`, which serialises per camera, replays a repeated
  `client_ref`, marks late reads `stale`, ignores low confidence, debounces by
  cooldown and only decides after the configured votes. The decision table
  covers assist/inspect, auto check-in attributed to the lot's system
  operator, unknown plates with a default category, blacklist, duplicate
  sessions, a full lot, and exits that never touch the session (`exit_unpaid`,
  `exit_paid`, `no_open_session`) while recording the pass flag. Pending and
  blocked events notify every active member once. Snapshots are attached by
  exact path, become `evidence_photos` for a decided entry and stay readable
  through a membership-based Storage policy.
- **Specs synced for ten delivered changes**: parking settings, public booking
  CAPTCHA, booking waitlist, offline conflict resolution, period comparison,
  occupancy forecast, cash anomaly detection, online payments, pass
  auto-renewal and merchant validations were implemented but still sat as
  active changes. They are archived and their deltas merged
  (`openspec/specs` now describes every capability, 41 specs validating);
  only the three hardware changes remain active.
- **Automated device-gateway E2E** (`test/integration/device_gateway_test.dart`,
  wired into `integration_test/app_flow_test.dart`): registers a device as a
  lot admin and speaks the firmware protocol against the live stack — `/v1/time`,
  heartbeat, replay `409`, clock skew `400`, tampered key `401`, recovery `200`
  and the audit events. No hardware needed; skips without the stack env.
- **Damage comparison replay harness** (`damage-compare/replay_test.ts` +
  `fixtures/replay/*.json`): recorded model answers go through the real
  normaliser with no images and no network. Nine cases pin the verdict rules
  — identical sets, confident new damage, low-confidence downgrade,
  pre-existing damage, glare forcing `insufficient_evidence`, a
  different-vehicle answer downgrading every claim, the twelve-finding cap,
  HTML stripped from descriptions and unknown zone/classification falling
  back to `uncertain`.

- **AI replay harness** (`report-assistant/replay_test.ts` + fixtures):
  deterministic, network-free regression of the agent loop — recorded RPC
  output and model scripts, expected figure values asserted — runnable in the
  CI `edge-functions` job. All 18 design cases are covered: per-category
  revenue, today's takings, payment split, percent change between periods,
  share percent, busiest hour, reservations, cancelled/expired holds,
  capacity, occupancy, daily trend, shift cash differences, WhatsApp
  failures, discounts, pass revenue with its caveat, the out-of-scope plate
  question with redaction, a quarter range, and a hostile category name.
  Two real bugs found and fixed: a legitimate percent-change figure was
  rejected by the answer validator (declared unit vs leaf unit), and the
  shift tool's bare-array projection could not be addressed by the path
  grammar.

- **SQL suite made wall-clock independent**: the forecast median fixture
  anchors on the most recent Wednesday before today (the profile window is
  relative to the run date) and the loyalty online-cap fixture uses a fixed
  past daytime window instead of `now() - 3 hours`, which crossed the night
  rate boundary and changed the fare depending on the hour of the run. The
  `payment_events` guard now asserts the invariant (an authenticated user
  sees no rows) instead of assuming a privilege error, which some Supabase
  images do not produce because of their default grants.
- **Fixture recorder** (`deno task eval:record`): re-runs a replay fixture
  against the real model and rewrites only its `model_script`, so the
  committed cases can be refreshed after a prompt or model change. It writes
  a file only when the run ends `ok` (a failure leaves it untouched and exits
  non-zero), and it is guarded like the other manual tasks (no key or CI →
  refuse). The script swap is a pure helper with three tests.

- **Damage live eval** (`deno task eval:damage`): reads labelled photo
  pairs from `DAMAGE_FIXTURES_DIR` (default `fixtures/pairs/`, no images
  committed), runs the production prompt/vision call/normaliser and scores
  the verdicts with the design's rules — zero tolerance for an all-clear on
  the angle/blur/vehicle-swap categories, at most one false positive across
  A+D and the right zone on at least 80% of the new-damage pairs. The
  scoring is pure and tested; the task refuses to run in CI or without a
  key, and `fixtures/pairs/README.md` documents the 24-pair plan, the
  capture protocol and the consent/blur requirement. The vision call is now
  one exported factory (`createVision`) shared by the function and the
  eval. Two tests pin the vision request itself (system prompt, image
  parts, `response_format: json_object`, model id) and the 502 mapping.

- **Damage verdicts are conservative by construction**: an all-clear now
  requires a confirmed same vehicle, at least three zones visible in both
  photo sets and no uncertain finding; otherwise the verdict is
  `insufficient_evidence`. The zone floor is `AI_DAMAGE_MIN_COVERED_ZONES`
  (default 3). Three replay cases and two handler tests pin the rule
  (different vehicle, two covered zones, the three-zone boundary).

- **Damage replay parity**: nine more normaliser cases — multi-photo
  pairing, foreign photo ids dropped and downgraded, missing exit photo,
  severity sort order, the quality caps, control-character and tag
  stripping, malformed `findings`, summary truncation and an unknown
  vehicle identity.
- **Live eval task** (`report-assistant/eval_live.ts`, `deno task
  eval:live`): runs the eighteen fixtures against the real model, scores
  tool selection, dates and figure values, prints a per-case report and
  enforces the design's 17/18 bar. Manual only: it refuses to run without
  `DEEPSEEK_API_KEY` or inside CI (`eval_guard.ts`, tested), and is not wired
  into the workflow.

- **Guided photo capture** (`core/widgets/capture_guide.dart`): a next-angle
  banner and slot chips shown at check-in and in the exit-photo section, plus a
  simple illustration dialog, so the entry and exit sets cover the same four
  corners plus an optional damage detail. Guidance only: it never blocks
  capture or submission.

- **Device gateway (`0128`–`0129`)**
  (`openspec/changes/add-device-gateway`). Hardware devices get their own
  per-lot identity, never a user account:
  - `lot_devices` (kind, name, SHA-256 key hash, show-once plaintext, enabled,
    last seen, monotonic sequence, firmware, rate window, offline marker) and
    the `device_events` trail. No audit trigger copies the hash; the event log
    is the audit. Admin RPCs register/rotate/update/delete/list devices, read
    events and set the offline threshold (`parking_settings.device_offline_minutes`).
  - Service-role-only `device_lookup`, `device_accept_request` (strictly
    increasing `X-Device-Seq`, ±5 min clock skew, per-device rate window,
    online/offline events) and `device_heartbeat`. `notify_offline_devices` and
    `purge_device_events` run from the jobs container.
  - `device-gateway` Edge Function: `GET /v1/time` and `POST /v1/heartbeat`
    with `X-Device-Key` (constant-time hash compare), no user JWT and no lot
    header from the device. The route table is ready for the camera, barrier
    and sensor changes.
  - Flutter `/devices` (admin, deferred): list with status, register with
    show-once key, rotate, enable/disable, delete, event history and the
    offline threshold; notification routes for device alerts. Rename exists in
    the cubit/API and awaits a UI affordance.

- **Damage comparison (backend, `0127`)**
  (`openspec/changes/add-ai-damage-comparison`). Exit evidence and the
  advisory AI comparison record, with a human review workflow:
  - `evidence_photos.phase` (`entry`/`exit`), `add_exit_evidence` (idempotent,
    max 5, same upload rule) and `check_out` left untouched.
  - `damage_comparisons` / `damage_findings`, `begin_damage_comparison`,
    `get_damage_comparison`, `review_damage_finding` (note required, re-open
    admin-only, audited) and the retention purge. Results are written only by
    the service role (`store_damage_comparison` / `fail_damage_comparison`),
    so an operator cannot forge an AI finding.
  - `damage-compare` Edge Function: caller-scoped begin, Storage-rendered
    photos (1024 px), DeepSeek vision (`image_url`) with a JSON answer,
    code-side normalisation (new -> uncertain when unsupported, 12-finding cap,
    overall verdict computed in code) and service-role store. Additive to the
    shared AI budget (`damage_compare`). Inert without the key.
  - Flutter: optional exit-photo capture in the settlement dialog, upload after
    a successful online check-out (same `clientRef` on retry), the
    `/damage-comparison` page (session-scoped, operator-accessible) with the
    advisory banner, verdict, findings, confirm/dismiss with a mandatory note
    and an admin re-run. Angle guidance and the evidence-sheet phase grouping
    remain pending.

- **Report assistant** (`0126_ai_usage`, `openspec/changes/add-report-assistant`).
  Admins ask a report question in Spanish or English and receive figures
  resolved from the existing read-only report RPCs, each with its source:
  - `_shared/ai` (DeepSeek/OpenAI-compatible `ModelClient`, typed errors,
    caller-scoped PostgREST, budget, SSE, deadline, safe logging) and the
    `report-assistant` Edge Function. Tools run with the caller's JWT and
    `x-lot-id` over `GET`, so RLS and `require_admin()`/`current_lot_id()`
    decide visibility; the function never reads the service key.
  - Closed tool allowlist (revenue, traffic, reservations, WhatsApp,
    occupancy, capacity, today, daily trend, shifts). The model never writes
    SQL, numbers or arithmetic: it returns figure recipes (call id + path) and
    the Edge Function resolves them from the real RPC output with integer math;
    the Flutter client re-verifies every figure from its raw sources.
  - `ai_features`/`ai_limits`/`ai_requests` with per-lot daily request/token
    budgets, reservation-before-call, usage accounting and a 30-day-floor purge
    job. Inert without `DEEPSEEK_API_KEY` (`configured:false`, no reservation).
  - `/report-assistant` (deferred, admin only, reachable from `/reports`):
    suggestions, live tool progress, answer cards with source sheets,
    budget chip, copy answer / figures CSV, and the four UI states.

- **Electronic invoicing** (`0124`–`0125`, `openspec/changes/add-electronic-invoicing`).
  Provider-agnostic, inert by default and with every DIAN rule marked as an
  ASSUMPTION pending the owner/accountant's confirmation:
  - `fiscal_settings` (mode `off`/`on_request`/`always`, issuer NIT/legal
    name/municipality, tax regime and one tax rate in basis points; prices are
    tax-inclusive and the tax is extracted from the amount already charged),
    `fiscal_resolutions` (authorized range per document type, one active per
    lot/type, gap-free numbering under a row lock) and `fiscal_documents` (the
    outbox and the legal record, immutable once numbered).
  - `issue_fiscal_document` runs **after** check-out (never inside it), so the
    11-argument `check_out` and offline replays are untouched. A POS document
    is issued without customer data; an invoice with NIT/CC/etc. A cron sweeper
    issues the default POS for paid sessions/pass charges in `always` mode
    after 10 minutes and warns before a resolution runs out.
  - Async outbox `pending -> sent -> accepted|rejected`, 8 transient attempts
    with backoff, `failed` + admin notification, retry with corrected customer
    data, and a full-reversal credit note that voids the original and frees the
    source for a new document.
  - Edge Function `fiscal-dispatch` + `_shared/fiscal_provider.ts` /
    `rest_fiscal_provider.ts`: service-role only, `{configured:false}` without
    `FISCAL_PROVIDER_*`, the token never reaches the client or a log line.
  - `/invoicing` (admin): issuer data, resolutions, document list with filters,
    retry and credit note. The check-out and pass-payment dialogs get an
    optional "Datos para factura" section; receipts and the history reprint show
    the number, CUFE and QR (or "documento electrónico en proceso").

- **Loyalty rewards** (`0122`–`0123`, `openspec/changes/add-loyalty-rewards`).
  A lot can reward its regular customers without any Dart-side money math:
  - Per-lot program (off by default): visits required, reward kind
    (`free_stay` with an optional cap, or a `fixed_amount`), minimum paid amount
    and minutes per visit, redemption mode (`auto` / `operator`), optional
    stacking with merchant benefits and the reward validity in days.
  - Accrual and redemption bookkeeping run in `trg_loyalty_session_closed`
    (AFTER UPDATE of `status`), so `check_out` keeps its 11 arguments. The
    trigger holds a per-plate advisory lock, counts at most one visit per plate
    per business day, never counts a redeeming/pass/lost/exempt/zero-charge
    stay, and **never blocks a customer from leaving** (any error becomes a
    `skipped(error)` visit plus a warning).
  - `fare_reward_step` (the no-op hook from the merchant change) now applies
    the oldest available, non-expired reward after the merchant lines; the
    reward value is capped so it never subsidises an online payment already
    made. Preview, check-out, receipts and a future reprint all show the same
    line, and a zero charge stays explained for the anomaly rule.
  - `/loyalty` (admin): program form, member list with search and a bounded,
    reasoned progress correction, and an impact report (visits by skip reason,
    rewards earned/redeemed/expired/available, discount given, top plates) with
    CSV and PDF export. A `loyalty_expire_rewards` job runs from the jobs
    container.
  - Check-in shows “Visita 4 de 5” / “Recompensa disponible” for the plate; the
    settlement dialog lets the operator use or skip the reward (or shows the
    automatic line), and receipts print the progress or the earned reward.

- **Dynamic pricing** (`0120`–`0121`, `openspec/changes/add-dynamic-pricing`).
  The lot can charge surge or valley rates without ever surprising the
  customer:
  - `pricing_rules` (vehicle group, occupancy band, weekday mask, local time
    window, multiplier and/or flat surcharge) with a lot floor/ceiling and a
    rounding step. One winning rule per entry (priority, then id); inert until
    the lot enables it.
  - The rate is LOCKED on the session by a `BEFORE INSERT` trigger
    (`pricing_lock`, immutable afterwards), so `check_in` keeps its 11
    arguments and offline replays are covered. A queued (offline) entry can
    never be surcharged, only discounted.
  - A public hold locks the price it promised; the session that consumes the
    hold keeps the cheaper of the two.
  - `fare_pricing_step` (the hook owned by the merchant change) now applies the
    stored lock; `fare_quote`, check-out, the preview, the public QR page and a
    reprint all show the same line. Pricing is a price change (`gross_amount`),
    never an adjustment line.
  - `/pricing` admin screen: settings, rule CRUD, a read-only simulation over
    the last 7/30/90 days (optionally with an unsaved candidate rule) and the
    real impact report. The check-in screen shows "Tarifa ahora" before
    committing, and the public booking page shows the current vs usual price.

- **Merchant agreements ("convenios")** (`0117`–`0119`,
  `openspec/changes/add-merchant-validations`). A neighbouring business grants
  a benefit to a parked customer without an app account:
  - `fare_quote` is now the single composer of what a session owes (base fare →
    pricing hook → merchant lines → reward hook → manual discount). Check-out,
    the preview and the public summary call it, so the four views can never
    drift; `fare_pricing_step` and `fare_reward_step` are no-op hooks for
    `add-dynamic-pricing` and `add-loyalty-rewards`.
  - `merchants` (audited, readable by the lot staff) + `merchant_credentials`
    (RLS with no policy/grant: SHA-256 token hash and bcrypt PIN hash, shown
    once) + `merchant_validations` (terms snapshot, one per merchant/session,
    daily/monthly caps, `pending` → `applied`/`forfeited`/`revoked`).
  - Public page `/validate?m=<token>`: the merchant validates a plate with its
    6-digit PIN. A wrong PIN returns JSON (the attempt counter must commit) and
    five in a row lock the merchant for 15 minutes; the page never sees
    sessions, plates of others or amounts.
  - Admin screen `/merchants`: CRUD, credentials (link + PIN shown once, with
    "new PIN" / "new link"), per-vehicle policy and a monthly settlement with
    CSV/PDF (`amount_owed` for merchant-paid, `courtesy_amount` for the lot).
  - Desk: the settlement dialog shows a collapsed "Convenio" section (online
    only, hidden for pass holders and lost tickets) that applies a validation
    and refreshes the preview; admins can remove a pending one with a reason.
  - Check-out stores `gross_amount` and `fare_adjustments`; receipts (screen,
    PDF, thermal), the vehicle history and the public page print the fare and
    one row per agreement; an explained zero charge stops being a cash anomaly.
  - Operators can apply a desk validation in their own lot but cannot manage
    merchants, revoke validations or read the settlement.

- **Monthly pass auto-renewal** (`0115`–`0116`,
  `openspec/changes/add-pass-auto-renewal`). A pass can be renewed from a
  WhatsApp link before it ends, without the desk:
  - Per-site switches: reminders (`pass_renewal_enabled`), payment links
    (`pass_renewal_payment_links`, only with online payments and COP) and the
    reminder cadence as text (`pass_renewal_cadence`, default `7,3,1`; checked
    by a regex, one message per pass and window).
  - `pass_renewal_offers` holds the planned next period and amount behind a
    192-bit token; the pass is created **only after** the payment is approved
    (an early pass would let the customer park free). The reminder job also
    expires stale offers and deactivates ended parents that already have a
    child (which `renew_monthly_passes` never revisits).
  - Public page `/renew?t=<token>`: masked plate, period, amount, pay button
    (or "renew at the desk" when links are off), skeleton/empty/error states
    and polling until the webhook marks it paid. The token only exposes the
    masked plate, dates and amount.
  - `pass-renewal-intent` Edge Function (service role) freezes the offer
    amount; `settle_pass_renewal` creates the child pass, marks its charge
    `online` (no shift, no cash) and notifies the lot. A second approval, a
    late approval after a cash renewal or a pass-covered payment raise an
    `online_payment_review` notification instead of double-charging.
  - `whatsapp_messages` gains `button_param` and a unique `dedupe_key`; the
    dispatcher appends the URL button (`pass_renewal_link`) when present. The
    folder is versioned in git now.
  - Admin list: "Enlace enviado" / "Renovada en línea" chips and a
    "Send renewal link" action (hidden without an owner phone or with the
    switch off); the online report lists pass renewals with `kind = 'pass'`.

- **Online payments with Wompi** (`0112`–`0114`,
  `openspec/changes/add-online-payments`). The customer can pay from the
  receipt QR and the desk closes the session without collecting cash:
  - Per-site opt-in (`online_payments_enabled`, COP only), a grace window
    (`online_payment_grace_minutes`, 5..120, default 15) and a minimum amount
    (`online_payment_min_amount`, default 1500). Without Wompi credentials the
    functions stay inert and the site behaves exactly as before.
  - `payment-intent` prices the stay **server-side** and freezes the amount in
    `payment_intents`; the gateway is signed with that amount, so the browser
    cannot change it. Five intents per session per hour, and a wrong plate and
    an unknown session answer the same (`SessionNotFoundError`).
  - `payment-webhook` is the only source of truth: the Wompi checksum is
    verified, `payment_events` makes it idempotent and `apply_payment_event`
    stamps `online_paid_amount` + `online_paid_at`. The redirect page only
    polls `payment_intent_status(reference, plate)`.
  - `check_out` applies `online_settlement_amounts(gross, paid, paid_at, exit,
    grace)`: inside the window the charge is exactly what was paid, after it
    the desk collects `max(gross, paid) − paid`. `online` is a **server-only**
    payment method (the client still cannot send it) and
    `amount_charged = online_paid_amount + desk_due`.
  - Shifts keep the online money out of `expected_cash` (`cash_sales` and the
    other desk methods are net of the online part) and add `online_sales`;
    `report_revenue.by_payment` splits an `online` row; a new
    `report_online_payments` lists approved/voided intents for bank
    reconciliation (`/reports` → "Pagos en línea").
  - Public page: `/evidence` shows the amount due, the pay button and, on
    return, polls for up to 180 s, then renders the exit deadline. The
    operator list shows a "Pagado en línea" chip and the settlement dialog
    hides the payment choice when nothing is due (or collects only the
    difference after the window, with a warning).
  - Rejected webhooks, amount mismatches, late approvals (session already
    closed), voids and pass-covered payments raise
    `online_payment`/`online_payment_review` notifications; refunds are a
    human decision.
  - `payments-reconcile` (jobs container/host cron) asks the gateway for
    pending intents older than 10 minutes, so a lost webhook is recovered
    through the same idempotent path. `expire_payment_intents` closes stale
    intents but an `APPROVED` event after expiry still counts.

- **Customer satisfaction survey** (`0111`, `openspec/changes/add-customer-feedback`).
  The receipt now closes the loop with the customer:
  - `session_feedback` stores **one answer per closed session** (1..5 stars and
    an optional comment up to 500 characters), lot-scoped and read-only for
    clients; only the `security definer` RPCs write it.
  - Public, plate-keyed page `/feedback?session=…&plate=…` (the plate is the
    access key, like `/evidence`): branded hero with the lot name, a 48 dp star
    selector, the counter on the comment, explicit loading / survey / already
    rated / submitted / invalid link / retry states. Open sessions explain that
    the visit can be rated after check-out.
  - Admin page `/satisfaction`: average (integer `average_x10`), answers plus
    the response rate against closed sessions, low ratings (≤ 3), the full 1..5
    distribution and the latest comments, with 7 / 30 / 90-day chips. Operators
    are refused by the router and by `feedback_summary` itself.
  - Discovery: the PDF and thermal check-out receipts print the survey QR when
    `APP_URL` is configured, the on-screen receipt preview shows it too, and the
    manual WhatsApp receipt appends the link. Without `APP_URL` there is no
    dangling code.
  - Online only by design: the server must verify the session and the one-answer
    rule, so nothing is queued in the outbox.

- **Cash anomaly detection** (`0110`,
  `openspec/changes/add-cash-anomaly-detection`). Eight deterministic rules over
  the rows the lot already has, so the admin stops finding the leak patterns by
  browsing:
  - Repeated shift shortages per operator, lost-ticket rate against the lot
    baseline, adjustments after close, zero-charge check-outs that are not
    passes, lost tickets on very short stays, discount share per admin, shifts
    open too long and sessions open for many days.
  - One row per anomaly (`cash_anomalies`), deduped per lot and subject so
    nothing is raised twice; a dismissed anomaly never comes back.
  - Thresholds live in `anomaly_settings`, **admin-only** (operators can read
    `parking_settings`), tunable from the new "Anomalías" screen.
  - Review workflow: acknowledge or dismiss with a note, audited with the actor.
    One summary notification per lot and run goes to the admins (deep link to
    `/anomalies`); low-severity findings stay in the page.
  - Detection and retention run from the jobs container. Everything is
    remote-only and read-mostly: nothing blocks or reverses a transaction.
- **Occupancy forecast** (`0109`, `openspec/changes/add-occupancy-forecast`).
  The home dashboard and the public page could only say how full the lot is
  *now*. The system now answers "will it be full at 6 pm?":
  - `occupancy_profile` stores, per lot, group, weekday and hour, the **median**
    of the last K same-weekday days, rebuilt by the job runner (six-hour
    throttle); `occupancy_grid` rebuilds the hourly net occupancy from the
    entry/exit timestamps and caps a stuck-open session at 72 h.
  - `occupancy_forecast` blends the profile with today's live deviation (fading
    15 % per hour), clamps to capacity, reports the first crossing as `full_at`
    and labels confidence from the sample count. Below the minimum history it
    says so instead of guessing.
  - The public page gets an aggregate-only strip ("¿Cuándo se llena?") through a
    new `forecast` key: levels, deadline and confidence, never counts or plates.
    `public_availability` is now a thin wrapper around
    `public_availability_base`, so later changes edit the base function.
  - `occupancy_forecast_backtest` replays the algorithm over past weeks and
    compares it with the profile alone ("Precisión del pronóstico" in reports).
  - Six per-lot settings through `get/set_forecast_settings` (RPC only).
- **Booking waitlist** (`0106`, `0107`,
  `openspec/changes/add-booking-waitlist`). When every category is full the
  public page used to say "call us" and the customer left. Now they can join a
  queue with name, mobile, plate, how long they can wait and how long they want
  the space held:
  - An offer is a **real hold** (`category_reservations.source = 'waitlist'`)
    created through the same capacity check as any other hold, so an offer can
    never overbook. Claiming extends it and flips it to a normal web booking.
  - FIFO per group; the dispatch runs inside the capacity-freeing transaction
    (check-out, released hold, repaired bay, raised capacity) with a try-lock so
    it can never block or break the original write. A missed dispatch lands in
    `waitlist_kicks` and the job drains it.
  - Limits: one active turn per plate, two per mobile, `waitlist_max_entries`
    per lot, the booking hourly ceiling and the same captcha gate.
  - Desk: "Lista de espera" section on `/reservations` (call, give the space,
    remove) and an admin dialog for the three settings. Lot members get
    notifications; the offer queues a `waitlist_offer` WhatsApp template.
  - Reports: `report_reservations` excludes unclaimed offers from the booking
    counts and adds a waitlist block.
  - Off by default (`waitlist_enabled`), and every waitlist call is online only.
- **Offline edits never overwrite each other silently**
  (`0105`, `openspec/changes/add-offline-conflict-resolution`).
  `vehicles`, `tariffs`, `categories` and `parking_settings` carry a `version`
  column bumped by a trigger only when the row really changes. Every client
  edit sends the version it was based on (and the `x-versioned-write` header
  the guard requires), so a concurrent change becomes a **conflict** instead of
  a last-write-wins overwrite:
  - Disjoint field edits **auto-merge** without asking (three-way merge on the
    cached base row, up to three rounds).
  - Overlapping fields are **parked** in the outbox and never replayed until
    the operator decides, from the sync badge: *Resolver conflicto* shows the
    before / mine / server values per field with keep-mine, keep-theirs and
    per-field selection. Deletes are covered too (delete vs edit, edit vs
    delete).
  - Settings save only the fields that actually changed, so a text edit cannot
    clobber a logo someone else uploaded.
  - `set_row_version_policy(true)` (after setting `min_app_version`) refuses
    version-unaware clients for a site; it is off by default.
- **Bot protection on the public booking page** (`0103`,
  `openspec/changes/add-public-booking-captcha`). Two controls per lot:
  - *Hourly ceiling*, no credentials needed: at most
    `parking_settings.public_booking_hourly_limit` public holds (default 20)
    are created per lot in any hour; the next one gets `BookingThrottledError`
    and a "try again in a few minutes or call" message. Cancelled holds still
    count; staff reservations neither count nor are refused.
  - *Cloudflare Turnstile*, inert without keys: the new `public-booking` Edge
    Function verifies the token with `TURNSTILE_SECRET_KEY` and books through
    `public_create_reservation_verified` (service role only). A lot with
    `public_booking_captcha = true` refuses the anonymous RPC
    (`CaptchaRequiredError`), so the captcha cannot be skipped with a direct
    call. Lot admins switch it with
    `set_public_booking_protection(p_captcha, p_hourly_limit)`.
  The web form renders the widget when built with
  `--dart-define=TURNSTILE_SITE_KEY=...`, blocks the submit until it is
  solved, and recovers from expiry/failure with a retry (ES/EN). With no keys
  and the switch off (default) the page books exactly as before, plus the
  ceiling.

- **Home trend card**: `0080_dashboard_trend` adds `dashboard_trend(p_days)`, a
  lot-scoped, operator-callable daily series (revenue, entries, exits) in the
  site's business timezone. Days without movement come back as zeroes, so the
  home dashboard paints the last 7 days as bars scaled to the best day, with
  weekly revenue/entries/exits totals, a quiet-week message, a loading skeleton
  and an admin shortcut to reports.
- **Week-over-week insight**: the home trend now loads fourteen days and
  compares the current week with the previous one (`+18 %` in success tone,
  warning tone when revenue drops, "same as last week" when flat). It is
  hidden when the previous week has no revenue to compare against.
- **Bay maintenance history**: taking a bay out of service (or bringing it
  back) now asks for an optional reason (3–200 characters) and records who,
  when and why in `parking_spot_events` (`0081`): lot-scoped RLS, written by
  `save_parking_spot` in the same transaction that changes the status, so the
  log cannot drift. The bay editor shows **Ver historial** with the last
  transitions (skeleton, empty and retry states); operators can read it, only
  admins can change a bay. Any map edit refreshes the home board.
- **Offline dashboard**: the home keeps the last successful occupancy, today,
  trend and capacity snapshot on the device (versioned JSON, one entry per
  site). When a load fails the operator still sees those KPIs with a
  "Sin conexión · datos guardados de las HH:mm" notice and a retry, instead of
  an empty dashboard; the live space board and inside list are hidden because
  they would be stale. A partial load (one RPC failed) never overwrites a
  complete snapshot.
- **Hourly traffic on reports**: `0082` adds `report_hourly_traffic(start,
  end)` (admin, lot-scoped, business timezone) with entries and exits for all
  24 hours. The reports screen renders a compact hour grid sized for the
  screen (4/6/8 columns), scaled to the busiest entry hour, with a peak-hour
  summary, per-hour tooltip/semantics, an empty state and a legend. A failed
  hourly RPC degrades to the empty grid without failing the report.
- **Month presets and hourly exports**: the report range now offers **Este
  mes** and **Mes anterior** with calendar boundaries, shown as chips in the
  filter bar (they wrap on phones instead of squeezing a segmented button).
  The CSV gains `hourly_entries`/`hourly_exits` raw rows and the PDF a
  "Tráfico por hora" table, both limited to hours with movement.
- **Audit search**: the audit screen has a debounced free-text field matching
  the entity id, table, actor (username/display name), plate and name — for
  example a plate from a support call — combinable with the table, actor and
  date filters. `0083` recreates `list_audit_log` with `p_search` and fixes the
  old ordering bug where the page limit was applied before the actor filter.
- **In-app evidence viewer**: `0084` exposes `photo_count` per session in
  `vehicle_history` (scoped to the active lot). The vehicle history now offers
  "Ver evidencias (N)" when a session has photos or videos; a bottom sheet
  signs Storage URLs on demand and shows a photo grid (tap to zoom) and video
  tiles with a play action, with loading, empty and error+retry states. Listing
  stays protected by the lot RLS; a file whose signature fails is kept as an
  unavailable tile instead of hiding the row.
- **Evidence from check-out**: the open-session row shows an "Evidencias (N)"
  chip when the car has photos/videos, so an operator can review the entry
  evidence without leaving the exit flow. It opens the same viewer and wraps
  with the other status chips on phones.
- **Evidence from records**: `0086` adds the photo count to `session_records`,
  so each activity-log row with evidence offers "Evidencias (N)" under its
  times. The log reuses the same viewer (signed URLs, zoom, video, retry); the
  evidence is only queried when the operator taps it.
- **First-steps checklist**: `0085` adds `lot_setup_status()` with the active
  site's categories, active tariffs, capacity/active bays and identity flags.
  Admins of a new site see a **Primeros pasos** card on the home with a
  4-step progress bar (categories, tariffs, capacity/map, address + phone) and
  a shortcut to the screen that fixes each step; operators never see it and it
  hides once the site is complete. A failed status call hides the card instead
  of showing a false "not configured" state.
- **Daily revenue chart in the PDF**: the exported report draws a compact bar
  chart of revenue by day above the table (scaled to the best day, with the
  first and last dates underneath), so the period's shape is visible without
  reading every row. Quiet periods keep zero-height bars and an empty range
  skips the chart.
- **Hourly chart in the PDF**: the hourly section now also draws 24 bars
  scaled to the busiest entry hour, with 00/06/12/18/23 labels above the
  table. Exits stay in the table, so the chart answers "when is the gate
  busiest?" at a glance.
- **Branded startup**: the app shows a splash (logo + loading) for the first
  frame while the session and lot memberships restore, instead of waiting on
  the network before the first `runApp` (a blank screen on slow links). The
  real app replaces the splash once the restore resolves; corrupt local
  storage falls back to login instead of leaving the splash forever.
- **Search vehicles by owner**: the registry search now matches the plate, the
  owner name or the owner phone (`plate.ilike` OR `owner_name.ilike` OR
  `owner_phone.ilike`, quoted so names with spaces/commas work), and the
  offline cache filter mirrors it. The field label/hint say so; owner data was
  already captured, so no schema change was needed.
- **Owner search in monthly passes**: the passes search now also matches the
  owner name or phone, for both passes and pending charges (resolved through
  the loaded vehicles); the empty state and count follow the same filter.
- **History from the registry**: each vehicle row has a "Ver historial"
  action (48 dp) that opens `/history?plate=…`, so finding a car by owner name
  or phone and reviewing its visits takes one tap. The row fits a 400 px phone
  with the three actions.
- **Check-in from the history**: a vehicle with no open session offers
  "Registrar entrada" in its history, opening `/check-in?plate=…` with the
  plate prefilled; a vehicle already inside keeps "Cobrar en caja".
- **Public booking page**: `/reserve?lot=<id>` is a public, mobile-first page
  served by the self-hosted web host. It shows the lot identity and real
  availability per vehicle category (`public_availability`, anon), lets the
  customer pick a category and duration (1/2/4/8 h), and creates a hold with
  plate, **name** and **mobile phone** (`public_create_reservation`).
  The confirmation carries the reservation code, until, lot contact, call and
  WhatsApp actions. Guards: 10-minute minimum / 24-hour maximum window, one
  active hold per plate, two active public holds per phone, invalid plates
  rejected, the name is required and the phone has to be a Colombian mobile
  (10 digits starting with 3, optional +57, stored without the country code),
  and a full category/group is refused. The capacity rules are
  shared with the operator path, and anon cannot read the reservation table.
  The page is linked from the public policy page and the evidence page.
- **Scheduled jobs actually run**: `docker-compose.yml` gains `supabase-jobs`,
  a small container that calls the retention/notification functions every 5
  minutes (expire unused holds, renew passes, overstay and expiring-pass
  alerts, purge old notifications/audit/idempotency/WhatsApp rows) and
  dispatches pending push/WhatsApp messages. Neither the stock Postgres image
  (no pg_cron) nor this host (no cron daemon) ran them before, so stale holds
  stayed `active` forever and push never left the queue.
- **Directions and live numbers**: the `/reserve` hero offers "Cómo llegar"
  (Google Maps search for the lot address, `core/utils/maps_launcher.dart`)
  next to the phone and WhatsApp actions, and the availability re-reads itself
  every minute without flashing the skeleton, so a customer deciding on the
  page never reads stale numbers.
- **Web login no longer hangs over plain HTTP**: the session was persisted with
  `flutter_secure_storage`, whose browser backend needs a secure context
  (HTTPS or localhost). On the LAN address the auth call succeeded but the
  storage call never resolved, leaving the Sign in button spinning forever and
  nothing in localStorage. The web build now uses GoTrue's localStorage store;
  mobile keeps the Keychain/Keystore.
- **The board refreshes after check-in**: coming back from "Registrar entrada"
  reloads the list, so the hold that just turned into a stay disappears
  instead of lingering until a manual refresh.
- **Month-over-month and year-over-year reports**: the reports screen has a
  "Comparación por periodo" section (6 or 12 months) with the month, the month
  before it and the same month last year — revenue, entries, exits, average
  ticket and stay, pass revenue and reservations. A running month is compared
  against the same elapsed days and labelled partial; a delta chip only shows
  when the base existed, had activity and is comparable. CSV and PDF export
  include it. New `report_period_comparison` RPC plus the missing
  `(lot_id, exit_time)` index.
- **Reservations CSV**: the board has "Copiar CSV" (visible rows, filters
  included) with the code, plate, category, ISO expiry, customer, phone,
  source, status and grace flag, escaped for Excel — reception can print the
  shift list or hand it to the accountant.
- **The web no longer needs the internet**: the release build ships
  CanvasKit inside the app (`--no-web-resources-cdn`), so a LAN without
  outbound access still renders; verified with gstatic/googleapis blocked.
- **The lot's cancellation reaches the customer**: when an operator cancels a
  web hold, `cancel_reservation` queues a `reservation_cancelled` WhatsApp
  (name, plate, lot) if automated messaging is on, so nobody travels for a
  space that is gone. Operator holds are untouched (no phone was collected).
- **Cover photo for the public page**: Ajustes has "Portada de la página
  pública" (wide image, `branding/cover_<lot>`, lot-admin RPC
  `set_branding_cover`); `/reserve` shows it as a 16:9 banner above the lot
  identity, with the logo and a placeholder when there is no cover.
- **Reminder before the hold lapses**: `notify_expiring_reservations()` queues
  a `reservation_reminder` WhatsApp one hour before `reserved_until` (only
  public holds with a mobile and automated WhatsApp on), stamped with
  `reminder_sent_at` so the 5-minute job never repeats it. The jobs service
  runs it every cycle.
- **Check-in by reservation code**: the check-in screen lists the active holds
  ("Buscar reserva (N)") with the code the customer shows (#7), the plate, the
  customer and the expiry; picking one fills the plate and runs the lookup, so
  reception does not have to ask for it.
- **Did the web page bring cars in?**: the reports screen has a "Reservas de
  cupo" section with the holds created in the period, how many came from
  `/reserve`, the share that turned into a stay, and the cancelled/expired
  count (`report_reservations`, admin, business-timezone window).
- **The grace window is a setting**: "Tolerancia de reservas (min)" in Ajustes
  (0..120, default 15) is the single value the capacity check, public
  availability, check-in and the board read. `0` disables it: the hold stops
  counting exactly on time.
- **One owner for the grace window**: the reservations board now loads through
  `list_active_reservations()`, which applies `reservation_grace()` and
  returns an `in_grace` flag. The Dart copy of the 15 minutes (and the
  PostgREST date arithmetic) is gone, so changing the window in SQL can no
  longer disagree with the app.
- **A full lot says so**: when every vehicle type is at capacity, `/reserve`
  hides the booking form (a form nobody can submit is a dead end) and shows
  "No hay cupo en este momento" with the call/WhatsApp actions; the code
  lookup stays, so a returning customer can free their own hold and the
  one-minute refresh brings the form back as soon as a spot opens.
- **The customer gets the booking on WhatsApp**: with "automated WhatsApp" on,
  a public hold queues a `reservation_confirmed` message (name, plate, time,
  lot) that `whatsapp-dispatch` sends once the Meta token and the approved
  template exist — nothing is sent while the switch is off. The queue now
  ages out pending rows too (90 days), so a lot without credentials does not
  accumulate them forever.
- **Grace window for late customers**: `reservation_grace()` (15 minutes) is
  honoured by the shared capacity check, `public_availability` and `check_in`,
  so a customer who arrives a few minutes late still has the space: the hold
  keeps counting until the window ends and check-in turns it into `used`
  instead of leaving a stale row. The board keeps those holds visible with an
  "En tolerancia" chip.
- **The reservation code reaches reception**: each card on the reservations
  board shows the code the customer was given (`#7 · Hasta 20:35`) and the
  search matches it, so the front desk can act on the number printed on the
  confirmation instead of asking for the plate. "Registrar entrada" on the
  card still opens check-in with the plate prefilled.
- **"Web only" filter**: the reservations board can show just the holds that
  came from the public page, next to "por vencer", and the filter chip resets
  with "limpiar filtros".
- **Prices on the public page**: each vehicle card shows the lot's real
  hourly tariff ("Desde $5.000/hora") from `tariffs` (`type='hourly'`,
  active), formatted with the lot currency; a category without a tariff says
  "Tarifa en recepción" instead of inventing a number.
- **"Already booked?" lookup**: the public page ends with a code + mobile form
  (`public_reservation_lookup`, anon) that retrieves the active hold and lets
  the customer cancel it without the confirmation screen. It returns null for
  a wrong code/phone, an expired hold or an operator hold, so only the
  customer's own visible booking is exposed.
- **Customers can give the space back**: the `/reserve` confirmation offers
  "Cancelar reserva" (with a confirmation dialog) and ends on a
  "Reserva cancelada" screen. `public_cancel_reservation(code, plate, phone)`
  (anon) only cancels `source = 'public'` holds and needs all three values, so
  a plate alone is not enough to free someone else's space; availability
  refreshes right away. The hold is marked `cancelled` (history is kept).
- **Operators run the reservations board**: `/reservations` joined the operator
  allowlist (with its "Ver reservas" shortcut on the home dashboard), because
  whoever is at the desk hands the web bookings to the customer. The management
  section on Home now lists only the sections the signed-in role may use.
- **Who booked from the web**: the reservations board now shows the customer's
  name and mobile, a "Web" badge for holds created on `/reserve`, and one-tap
  call/WhatsApp actions, so the front desk can reach the person before they
  arrive. Search matches the plate, the name or the phone.
- **Web bookings alert the lot**: every public hold leaves a
  `public_reservation` notification for every active member of the lot (admins
  and operators, who now work the board), with the plate, the customer and the
  expiry in the lot's timezone; tapping it opens the reservations board.
  Deduplicated per reservation and user.
- **Emergency action**: a red police icon in every app bar (and an entry in the
  desktop sidebar footer and the phone drawer) opens a one-tap panel with the
  site location, the nearest police quadrant and a large **Call now** button.
  The quadrant number is configured in **Ajustes → Emergencias**
  (`parking_settings.police_phone` in `0079`, 3–15 digits). Until it is set,
  the panel falls back to the national emergency line **123** and admins get a
  shortcut to settings; operators see a note to ask the administrator.
- Vehicles now keep **optional owner details**: a full name (`owner_name`) and
  the existing phone. Admins can set/edit them from the vehicle list or the
  vehicle history, and both are optional (a plate without them works as
  before). `0078` adds the column + validation, returns `owner_name` from
  `update_vehicle_flags`/`vehicle_history`, and the history offers a single
  "Datos del propietario" dialog for name + phone (useful for monthly passes or
  when an owner leaves the keys). The monthly-pass tile shows the owner name.
- Monthly passes now take the amount from the **tariffs list**: the dialog
  prefills the active `monthly` tariff of the selected vehicle's category,
  follows the vehicle change, and offers "Usar tarifa mensual (…)" when editing.
  `MonthlyPassesCubit` loads tariffs alongside vehicles; no manual retyping.
- About copy now presents Paul as a **Systems Engineer with 7+ years in web and
  mobile development**, explicitly including backend/database/infrastructure,
  instead of "Flutter apps only"; English and Spanish updated.
- Navigation cleanup: the sidebar's preference icon row is gone. The footer now
  has **Ajustes** (language, appearance, auto-lock, help) and **Acerca de**
  entries; the mobile drawer mirrors them. `PreferencesPage` lives at
  `/preferences` and is available to operators. About now lists both
  developers (Paul Realpe/DevPaul and Jimmy Realpe) with their sites.
- The public evidence page now carries the site's identity and contact: name,
  logo (public branding bucket URL), address/schedule, a **Call** button and a
  direct **WhatsApp** button with a message prefilled with the plate. Data comes
  in the `public-evidence` response (`lot` object), so the customer needs a
  single request and no login.
- Public evidence QR now shows the parked time and the price: `0077` adds
  `public_session_summary(session, plate)` (plate-keyed, anon callable) with
  duration, currency, current fare/charged amount and pass coverage; the
  `public-evidence` function returns it and the public page renders two metric
  cards ("Tiempo en el parqueadero" / "Valor estimado" or "Total cobrado").
  `Money.formatAs` formats with the summary currency without changing the
  ambient site currency.
- Contract tests for the client/server JSON shapes (vehicle, user, category,
  monthly pass, parking session, lot member) and domain parsers (public lot
  profile, pass payments, today summary, session records, lots). Coverage
  floors raised: global 78 %, domain 47 %, infrastructure 38 % (application
  stays 90 %).
- Help center (`/help`, operators included): searchable, localized how-tos for
  opening a shift, charging, reprinting, reconciliation, cash movements,
  check-in evidence, reservations, passes, offline work, auto-lock and update
  notices. Reached from the drawer and the desktop sidebar.
- Minimum app version (`0076_min_app_version.sql`): each site can set
  `min_app_version` (validated `major.minor[.patch]`, exposed by
  `public_lot_profile`). Older builds see a persistent, localized update banner
  above the content instead of failing with contract mismatches.
- Idle lock: after a configurable period without pointer/keyboard activity the
  app hides behind a PIN screen (GoTrue re-login, 5 attempts then sign-out).
  The timeout is a device preference (off/1/5/15/30 min, default 5) chosen from
  the drawer or the desktop sidebar; the session and outbox are preserved.
- Vehicles: admins can **edit** a vehicle's category, brand and color from the
  list (plate stays immutable as the ticket/history key). The repository update
  path existed but was unusable because `0075_vehicle_update_grant.sql` was
  missing; the grant is added and RLS still restricts writes to admins.

### Hardened

- Check-in no longer downloads the 200-vehicle suggestion page on open: known
  plates load when the operator types the second character (a failed attempt
  is remembered so typing does not hammer the endpoint). On open it also
  refreshes only the **capacity snapshot** when the shell already has the
  dashboard loaded (one request instead of the six/seven KPI reads); a
  successful entry still does the full refresh so home counters stay current.
- Shift, reservations and monthly-pass screens load their independent reads
  concurrently instead of chaining round trips: current shift + history,
  active reservations + categories, and passes + pending payments + vehicles +
  tariffs now start together (each keeping its own failure handling). Tests
  gate the first call and assert the second already started.
- Home dashboard reads are concurrent: occupancy first, then today, trend,
  capacity, the space board and the inside list run together (each degrading on
  its own), instead of six serial round trips.
- Ops: optional `BACKUP_REMOTE` offsite copy with `rclone` (job fails if the
  copy fails), backup-age and disk warnings in `healthcheck.sh`, and systemd
  units/timers for healthcheck, cron and nightly backups
  (`docs/operations-systemd.md`).
- Supabase traffic now goes through `ResilientHttpClient`: a 20 s timeout per
  request (storage uploads exempt), automatic retries for idempotent
  GET/HEAD on timeouts, connection errors and 502/503/504, and **no transport
  retries for writes** (the RPC/outbox layer owns idempotency). Timeouts,
  retries and failed requests are counted and shown in `/diagnostics` under
  "Client network".
- `tool/dev-up.sh` brings the whole demo up with one command (stack, migrations,
  public host, Chrome dev, LAN APK on the connected phone).
- `0074_statement_timeouts.sql`: PostgREST roles get `statement_timeout`
  (15 s authenticated, 5 s anon) and `idle_in_transaction_session_timeout`
  (30 s / 15 s), so a runaway request cannot pin a connection. The SQL suite
  asserts the role settings.
- CI also builds a **release** APK (tree-shaking/R8) after the debug build, so
  release-only failures are caught before shipping.

### Changed (UX)
- The home KPI grid paints `SkeletonCard` placeholders (shared pulse, static
  under reduce motion) while the first dashboard load is in flight, instead of
  mixing a progress bar with cards that appeared one by one.
- Charge rows show a busy spinner, ignore double taps and are fully tappable.
- Payment dialog: live total after discount, per-field errors, "Cobrar $X"
  button, "Exacto" and banknote shortcuts for cash received.
- Check-in: sticky submit bar, category chips (≤5), "Escanear placa", charge
  shortcut when the plate is already inside; free bays open check-in for that bay.
- Receipt summary prints in one tap; keyboard-safe cash count sheet and shift
  dialogs; 48dp icon targets; slot cells scale with text size.

## [Unreleased] — 2026-11 (SQL integrity fixes `0072`/`0073`)

### Fixed

- **Billing (`0072_billing_integrity.sql`)**: `fare_breakdown` rounds the stay
  up to whole hours **once** (`ceil(total_secs / 3600)`) and spreads them over
  the day/night buckets of each calendar day by largest remainder
  (`allocate_billable_hours`, ties to the earliest bucket); the daily cap still
  applies per day. 23:59→00:01, 23:30→00:30 and 17:58→18:03 (night start) now
  bill one hour. Output shape unchanged.
- Tariffs must belong to their category's lot (composite FK
  `tariffs(category_id, lot_id) → categories(id, lot_id)`); `fare_breakdown`
  only reads tariffs of the category's lot.
- `has_pass` in `check_out`, `check_out_preview`, `slot_board` and
  `open_sessions_view` only counts passes of the session's lot.
- Lost ticket: the fee comes from the session lot's settings (was lot 1);
  `gross = greatest(fare, lost_ticket_fee | daily tariff | 0)`; a
  `monthly_pass` method is rejected with `LostTicketPassMethodError`.
  `check_out_preview` adds `lost_ticket_amount` (minor units).
- Offline exits older than 12 h raise `StaleExitTimeError`; the server close
  time is stored in the new `parking_sessions.closed_recorded_at`.
- **Shifts (`0072`/`0073`)**: `check_out`, `add_cash_movement` and
  `register_pass_payment` attach only to the actor's **open** shift and lock it
  `FOR SHARE`, so `close_shift` (`FOR UPDATE`) waits and counts them. Replays
  after a close go to the current open shift, else to no shift.
  `shift_totals` authorizes lot admins (`is_lot_admin`), fixing `list_shifts`
  for them.
- **Capacity (`0073`)**: `create_reservation` takes check-in's advisory locks
  in the same order (group via `category_group(name)`, then category),
  avoiding oversell and ABBA deadlocks.
- **Passes (`0073`)**: `renew_monthly_passes` uses each lot's business date,
  renews only passes whose `end_date` is before local today (a pass stays
  valid on its last day) and keeps calendar-month periods
  (`pass_period_months`); other periods keep their day count.
- **Evidence (`0073`)**: `check_in` requires every photo/video path to be an
  `evidence` object owned by the caller and not already referenced
  (`EvidenceNotFoundError` / `EvidenceAlreadyUsedError`);
  `evidence_photos(file_path)` is now unique.
- **Notifications (`0073`)**: `close_shift` and `notify_session_event` format
  amounts in the lot currency (`format_money`: `$5.000` COP, `US$1,234.50`
  USD), matching `Money.format`.

## [Unreleased] — 2026-10

### Added

**Production hardening**

- `0069_scale_hardening.sql`: `pg_trgm` + a GIN index for plate search, hot-path
  composite indexes (sessions per lot/entry, passes per lot/end, active
  reservations, notifications per lot/user/date) and guarded invariants
  (`end_date >= start_date`, non-negative pass and charged amounts). SQL suite
  covers the indexes and the three constraints.
- Friendly `RouteErrorPage` for unknown or broken deep links, with a one-tap
  return home (router `errorBuilder` + test).
- RLS guard: the SQL suite fails when any `public` table lacks RLS;
  `0070_lock_migrations_table.sql` enables it on the runner's
  `schema_migrations` and revokes `anon`/`authenticated` access.
- Branded first paint: the Android cold-start window uses the brand background
  with the app mark centred, and the web build shows a dark splash with the
  icon until Flutter's first frame (removed automatically).
- `0071_retention_schedule.sql` completes the `pg_cron` schedule (audit 365 d,
  WhatsApp 90 d); the host cron fallback already called both functions.
- `BACKUP_KEEP=N` prunes old archives while keeping the newest N.
- CI now compiles the Android debug APK (with placeholder defines) in addition
  to the release web bundle.
- Backups fail if `pg_restore --list` rejects the dump, and each backup ships
  `SHA256SUMS` for integrity checks.
- The public static host sends baseline security headers and gzip for
  JS/wasm/JSON/SVG.
- CI now runs `flutter test --coverage` + `dart run tool/check_coverage.dart`
  (global ≥ 70 %, application ≥ 90 %, domain/infrastructure ratcheted) and pins
  the same Flutter beta as local (3.50.0-0.1.pre).
- `/about` shows the build name and number (`FLUTTER_BUILD_NAME`/`NUMBER`).
- `docs/production-readiness.md`: SLO targets, infrastructure, schema guards,
  security, resilience, observability, release checklist and known limits.

**UI/UX pass across every module**

- Create/edit dialogs (user, vehicle, tariff, reservation, monthly pass, site,
  category capacity) share a `DialogHeader` with a tonal icon, title and hint.
- Diagnostics opens with a health banner: a calm "Todo en orden" block or the
  number of items needing attention, above the summary metrics.
- Shift: the opening form leads with a tonal lock, title and hint, the amount
  field shows the currency symbol and the button keeps a 48 dp target; the
  closed-shift card shows balanced/warning icon and chip plus expected/counted
  metric cards before the difference row.
- Reports: the range presets, date picker and all-sites toggle live in one
  filter card with the selected period as summary (matching the other lists).
- Dialog layout guard: a 400 px regression test pumps the vehicle, tariff,
  user, site, reservation, monthly-pass and capacity dialogs and fails on any
  layout exception (the class of bug behind the squeezed payment methods).
- Dev networking: `tool/run-android.sh` defaults to LAN mode (no `adb reverse`
  dependency), `tool/android-doctor.sh` prints host/device/port diagnostics and
  `tool/run-evidence-web.sh` recreates the public host after a restart.
- Expired sessions now explain themselves: a 401 emits
  `AuthUnauthenticated(expired: true)` and the login screen shows a live-region
  "session expired" banner instead of a silent return.
- Settlement dialog: the four payment methods are wrapping `ChoiceChip`s, not a
  segmented control — a segmented row squeezed and overflowed on phones with
  rotated labels (fixed after a device screenshot).
- Settlement dialog: payment methods are a segmented choice, cash sits in a
  tonal panel with a large change figure, errors use an inline banner, the
  currency symbol/format come from `Money` (no hardcoded `$`, USD decimals
  parse correctly) and the confirm action has an icon.
- Notifications gain a type filter (all, check-in, check-out, passes, overstay,
  shift) in the app bar, with a clear-filters empty state.
- About the developer (`/about`, public): DevPaul identity with the capybara
  logo, role, bio, website/GitHub/LinkedIn/Instagram links, the app summary
  with its version, and the "Hecho por DevPaul" / "© 2026 DevPaul. All rights
  reserved." notices (hero chip, app card and page footer). Linked from the
  drawer, the desktop sidebar and the login footer.
- Empty/error blocks are truly centered on wide pages: `CenteredScrollable`
  now fills the available width instead of shrink-wrapping to the widest line
  (monthly passes, reservations, history and every other empty state).
- Notifications label each row with its type (check-in, check-out, pass,
  overstay, shift) next to the timestamp.
- Shift history rows are cards with a balanced/warning avatar and separate
  sales/difference lines (difference highlighted when it does not balance).
- Public pages: `/policies` opens with a branded identity card and renders the
  contract as numbered clauses; the `/evidence` gate is a centered card with a
  tonal lock and a 48 dp unlock button. Both use card skeletons while loading.
- Vehicle history renders movements on a timeline rail (dot per visit, open
  stays highlighted).
- Check-in: the form is split into "Vehículo" and "Evidencia" sections with
  hints, a live pulse chip (`N dentro` / active holds) above the plate field,
  and the submit button gains an icon and a 48 dp target.
- Settings: wide screens get a section chip index (identity, spaces, evidence,
  messaging, preferences, legal) that scrolls to each block.
- Check-out: the plate search and QR button sit in a filter card with the
  "N inside" count, open sessions render as cards with a long-stay avatar and
  the empty lot explains the next step with a check-in CTA.
- Settings opens with a branded header card (tonal logo, site name and logo
  action); chip labels truncate instead of overflowing on narrow rows.
- Reports: total revenue opens as a primary metric card with the period and
  previous-period delta; pass revenue, discounts, WhatsApp counters and
  occupancy are metric cards too, and every block uses the shared section
  header.
- Diagnostics: top metrics for open sessions, pending queue and alerts, section
  headers with divided rows, warning chips and tonal avatars on WhatsApp/error
  rows.
- Categories, tariffs, vehicles and sites render as cards with tonal avatars;
  vehicles add a filter bar with the result count.
- Contact is a branded card plus tappable rows with tonal icon avatars; the open
  shift card shows its status chip.
- Mobile app bar keeps only the notification bell and sync badge. Language,
  appearance and sign-out moved to the drawer (with the current value as
  subtitle and a bottom sheet to switch), and the drawer header gained an
  explicit close button. On desktop the same preferences sit in the sidebar
  footer next to the account card.
- The scan-to-check-out shortcut is now hidden on every management route
  (vehicles, tariffs, categories, diagnostics, audit, sites, reservations,
  passes, users, reports, settings); it stays on the operator screens.
- Side navigation: branded logo tile and role dot, hairline under the header,
  rounded nav pills with a primary accent bar for the active page, denser
  nested management rows under a guide line, a count badge and rotating
  chevron on the management accordion, active-site card with icon tile and a
  user card with gradient avatar, online dot and compact logout; the collapsed
  rail keeps tonal icon squares, tooltips and the avatar. Tokens and
  `ColorScheme` only.
- Sign-in screen: on wide screens it splits into a tonal brand panel (identity,
  tagline and the three operator jobs) and a bordered form card; phones keep
  one column with the compact brand header. The PIN can be revealed with an
  explicit toggle, errors render as an inline high-contrast banner (live
  region), the button keeps a 48 dp target and device language/appearance pick
  from the corner before signing in. The debug banner is gone.
- Capacity reservations: summary metrics (active / expiring soon), a filter
  card with plate search and "expiring only", cards that show the hold window,
  category chip, notes and warning countdown, and an empty state that explains
  holds and creates the first one.
- Monthly passes: summary metrics (active passes and pending payments with the
  amount due), filter card with plate search and "active only", section
  headers for pending payments and registered passes, a typed empty state and
  no-match state with a clear action.
- Categories and tariffs empty states explain what is missing and offer the
  matching create action.
**UI/UX pass across every module**

- Shared UI kit (`core/widgets`): `SectionHeader`, `MetricCard`, `FilterBar`,
  `SkeletonCardList`/`SkeletonTable`, and upgraded `EmptyState`/`ErrorState`
  with a title, tonal icon, explicit call to action and localized retry.
  Documented in [`docs/ui-kit.md`](docs/ui-kit.md).
- Notifications: grouped by day (today / yesterday / earlier), unread filter
  with a count, tonal type icons, unread emphasis and an empty state that leads
  to the records page.
- Audit: filter card with the entry count and date chip, localized action chips
  (create/update/delete), row dialog that compares **before → after** per field
  and a clear-filters empty state.
- Users: search by name or username, role segments, initials avatars, role
  chips and a first-user CTA.
- Records: search and range filters inside one card with the result summary,
  exports behind a single menu and a title on the empty state.
- Home: quick actions as 48 dp tiles, section headers with hints for quick
  actions and the live summary.
- Vehicle history: visit/spend as `MetricCard`s and a section header for the
  movement list. Shifts and spots use card skeletons and empty states; settings
  reuses the shared section header.
- Currency labels stop hardcoding COP: "Valor", "Descuento" and "Base inicial"
  follow the site currency (the symbol comes from `Money`).

**Multi-currency (COP/USD) and Spanish/English**

- `parking_settings.currency` (`0068`, `COP` default, `USD` allowed) is exposed
  by `public_lot_profile`. Amounts remain integers in the currency minor unit
  (COP pesos, USD cents); `core/money` formats `$5.000` / `US$50.00`, parses
  operator input with either separator and writes CSV in major units. The
  currency is ambient (`Money.configure` from `BrandingCubit`), so screens,
  PDFs, printed receipts, fare breakdowns, cash counting and the shift drawer
  adapt with no per-widget plumbing. Ajustes has a currency selector and
  money inputs accept decimals for USD.
- The interface is translatable between Spanish and English with a device-level
  preference (`LocaleCubit`, Hive `preferences/locale`): system, Español or
  English from the translate button in the home app bar. Tests without the
  cubit keep the Spanish `defaultLocale`.

**Operator UI/UX (space board and settlement)**

- Home **space board** (`slot_board()` + `SlotBoardCard`): virtual capacity
  cells for cars+pickups and motorcycles with four semantic states (free,
  occupied with plate and elapsed time, reserved, and the skeleton/empty/error
  states), per-group headers (`free / capacity`), filter chips with icons
  (all/cars/motorcycles/holds) and 44×48 dp targets. Tapping a vehicle opens a
  sheet with its exact entry time, a one-second clock, pass/keys/photo chips,
  the server fare breakdown and a direct exit.
- Settlement dialog explains the charge: elapsed time, billed day hours ×
  hourly rate, night hours × nightly rate, daily cap, total, and the payment
  methods with icons. A monthly pass shows as covered; a failed preview still
  lets the operator charge.
- `fare_breakdown` (`0053`) is the single source of truth for money:
  `calculate_fare` is a thin wrapper over it and `check_out_preview` returns the
  breakdown, so the explanation can never drift from the charge.
- The occupancy KPI adds a radial gauge (percentage as text) next to the
  existing bar.
- Check-in suggests known plates after two typed characters (tap to fill and
  look it up); it is optional and never blocks the manual field.
- Cash closing is safer: the close/adjust dialogs show the **expected cash**
  and a live **difference** while typing, and a **denomination counter**
  (100.000 → 100 COP notes/coins) totals the drawer and fills the counted
  amount, so the arqueo is arithmetic the app does, not the operator.
- On-screen alphanumeric keypad (`PlateKeypad`) for touch cabins: opens from the
  plate field and the check-out search, 52 dp keys, backspace/clear, respects
  the plate length limit and feeds the normal lookup/debounce.
- Admins can **release a hold from the board**: tapping a reserved cell opens
  its sheet with "Cancelar reserva" (confirmation, snack, board reload); the
  reservation id is resolved from the active list by plate + expiry, so the
  board payload stays small. Operators do not see the action.
- **Physical parking map (drag & drop).** Admins lay out the site once in
  `/spots`: add bays, drag them on a grid, rename them, take them out of
  service or delete them (`parking_spots`, audited). Each bay has a code,
  group (cars / motorcycles / heavy) and grid position. Check-in then offers
  that group's free bays (default "Automatic" = first free, top-left first) and
  `check_in` assigns the bay; the home board paints the real map with the car
  in its bay and the fare sheet shows the spot. With a map, the group's capacity
  **is** its active bays (`0058`), out-of-service bays are never offered, and
  holds obey the same limit. Deleting a bay clears the reference on old
  sessions instead of blocking (`0059`). The entry receipt/snackbar names the
  assigned spot.
- **Print no longer hides behind the receipt.** "Imprimir" closes the receipt
  dialog first (post-frame) and then opens the print sheet, so the
  printer/PDF choice is always on top.
- **Mobile navigation: 5 tabs + drawer.** The phone layout keeps four main
  destinations (Inicio, Entrada, Salida, Registros) and a fifth **Menú** tab
  that opens a drawer with the rest (notifications, contact, management
  sections for admins) plus the site/user header and sign-out; the wide layout
  keeps the sidebar.
- **Cash received and change are stored.** The amount handed over and the
  change go into `parking_sessions.cash_received/cash_change` (`0067`,
  `check_out(p_cash_received)`); short cash is refused server-side and the
  receipt (screen/PDF/thermal) prints "Recibido" and "Cambio".
- **Cash change and card type at settlement.** Cash payments ask "how much did
  the customer hand over?" and show the change (or shortfall) live, blocking the
  charge when the cash does not cover the total. Card payments ask **debit or
  credit** and store it in `parking_sessions.card_type` (`0066`,
  `check_out(p_card_type)`, required for cards); receipts and the PDF/thermal
  print "Tarjeta débito/crédito".
- **Editable legal policy / service contract.** Ajustes gains a "Policies and
  contract" section with the full text (seeded from a server default template
  with `{{parking}}`, `{{address}}`, `{{schedule}}`, `{{phone}}` tags), a
  "Restore template" action (`reset_legal_policy`) and a preview. The public
  evidence page links to `/policies?lot=..`, where the customer reads the
  contract with the tags filled in — no login, identity/contact/policy only
  (`public_lot_profile`, `0065`).
- **Shareable evidence with the ticket.** Every receipt now prints two codes:
  the **check-out QR** (the plate) is bigger (176 px on screen / 140 in the PDF)
  and, below it, a **smaller evidence QR** linking to the public page
  `/evidence?session=..`, where the vehicle's photos and videos are shown after
  the customer types the **plate as the access key** (no login; the link alone
  is not enough). The page fetches
  short-lived signed URLs from the new `public-evidence` Edge Function, which
  verifies the session + plate and never exposes other sessions. Requires
  `--dart-define=APP_URL=<public app URL>` so the printed link is reachable.
  `tool/evidence-web.nginx.conf` serves the public build with the SPA fallback
  needed by the path URL strategy (dev host runs on port 8080).
- **Optional walk-around video at check-in.** The operator can record a short
  clip (max 60 s, 50 MB) of the vehicle's condition; it is optional like the
  photos, uploads to the same evidence bucket and is stored as
  `evidence_photos.kind = 'video'` (`0064`) so retention/archive and the
  membership read policy keep working. The check-in response and the space
  sheet show the video count, and the queued (offline) check-in persists the
  clip until it replays.
- **Records filters and exports.** The log filters by business-date range
  (All / Today / 7 days / 30 days or a custom picker, `0063`) next to the plate,
  shows the matching total and can export the **whole filtered set**: CSV to the
  clipboard (raw numbers, RFC 4180 quoting) or a PDF with a summary and one row
  per session, shared through the OS sheet.
- **Records section.** New `/records` page (nav "Registros" and the home
  shortcut) lists the site's latest sessions with plate, entry → exit,
  duration, charge or "Dentro"; the plate filter is server-side and debounced,
  the header shows the matching total (how many times that vehicle entered),
  paging loads more, and tapping a row opens that vehicle's full history
  (visits, spend, notes, WhatsApp). Backed by `session_records()` (`0062`),
  lot-scoped and tested for filter/paging/isolation.
- **Settings form reorganized.** The page is split into Identity / Spots and
  map / Evidence / Messaging sections with even spacing between fields (the
  helper lines no longer collide with the next outline) and two-line helpers.
  When a site already has a map, the per-group "out of service" counters are
  replaced by a note with the bays under maintenance and a link to the map,
  because out-of-service is then a per-bay state.
- **Occupied bays are blue.** Filled bays use the primary (blue) tint while
  free bays stay green and maintenance stays grey/hatched, so a car inside is
  obvious at a glance on the dashboard, the check-in picker and the virtual
  board (holds keep amber). Covered by a color regression test.
- **Check-in picks the bay on the map.** The "Espacio" section draws the
  configured layout (same cells as the dashboard): free bays are tappable,
  occupied ones show their plate, maintenance is striped and holes keep the
  shape; "Automatic" stays the default (server takes the first free bay).
- **Board map alignment.** Dashboard bays now scale uniformly to fit the card
  (`SpotCellView` 56–72 px, same gap as the editor), empty holes are exactly the
  same size as filled bays, and the "N vehicles with no spot" note has a
  singular form.
- **The configured capacity is the number of bays.** The map editor shows
  `drawn / configured` per group (`0060`): a group cannot take more bays than
  its capacity and cannot drop below it (lower the capacity in Ajustes first);
  the add dialog disables full groups and the server enforces the same rule
  (`SpotCapacityReachedError` / `SpotCapacityRequiredError`). `capacity_snapshot`
  exposes the configured target next to the drawn count (`0061`), so the editor
  keeps the right goal after the first bays exist. The editor and the
  dashboard board share one `SpotCellView` (72 px bays, 6 px gaps, same colors,
  stripes and icons), so the dashboard draws an exact copy of the configured
  layout.
- **Live activity notifications.** Every check-in/check-out now notifies the
  whole site (all active members, not only admins) with the actor's name, the
  plate and the charge on exits (`0056`), so the admin desk sees the operator's
  phone activity and the phone sees the web's, through Supabase Realtime. The
  snackbar is localized from the payload, the inbox keeps the row, and the
  acting device ignores the echo of its own write (`LocalActivity`).
- **Realtime refresh.** Receiving an activity alert now refetches the data as
  well as showing the snackbar: the shell reloads the dashboard and shift
  summaries, the check-out list reloads (preserving the search) and the check-in
  open sessions/holds reload, so the other device never shows a stale counter.
- **Realtime fix.** The notifications policy used `current_lot_id()`, which
  Realtime evaluates without the `x-lot-id` header: the subscription died with
  `LotRequiredError` and live snackbars never arrived. It now uses the
  security-definer `can_read_lot()` membership check (`0057`), verified with a
  real WebSocket subscription (join → check-in → `postgres_changes` payload).
- **Out-of-service spaces.** Admins can take car or motorcycle spots out of the
  usable pool in Ajustes (`car_out_of_service`, `moto_out_of_service`). They
  stay in the configured capacity, are painted as striped "Mantenimiento" cells
  on the board, and are never offered: the capacity guard, reservations, the
  dashboard snapshot and the check-in remaining-spaces labels all use
  `usable_capacity()` (`capacity - out_of_service`, `0` capacity = no limit).

**Core operations**

- Offline-first check-in/check-out with a Hive outbox, idempotency keys
  (`client_ref` generated before the first attempt), client-captured times with
  server-side clock-skew validation, and an optimistic pending session.
- Time-based billing in SQL: hourly with per-day ceiling, daily cap, night
  window that replaces the day tariff, monthly pass → 0, per-day boundaries in
  the site's `business_timezone`.
- Cash shifts ("arqueo"): opening float, withdrawals/deposits, expected vs
  counted cash, difference, close notifications, and admin-only corrections
  with a mandatory reason stored in `shift_adjustments`.
- Payments: payment method required at check-out, admin discounts with a
  mandatory reason and audit trail, lost ticket charging the full daily tariff
  with a reason, monthly-pass charges collected into a shift.
- Capacity per category with reservations: active holds consume capacity, a
  check-in consumes the plate's hold, and expired holds are released.
- Vehicle registry with notes, admin-only blacklist that blocks check-in, and a
  plate history showing every visit with its site, amount, discount, ticket and
  loss-of-ticket flag.
- Evidence photos at check-in (Storage) with per-site retention and a scheduled
  `evidence-archive` function that deletes objects and rows past the window.

**Multi-site**

- `parking_lots` + per-site membership/roles; every site-owned table carries
  `lot_id`; capacity, tariffs, shifts, passes, reservations, settings, reports
  and notifications are site-scoped.
- Mandatory `x-lot-id` header validated against membership
  (`LotRequiredError` otherwise); offline replays carry the captured lot through
  `resolve_lot()`.
- Per-site branding (logo object `branding/logo_<lotId>`), per-site evidence and
  settings, lot switcher in the shell, admin `/lots` page with member roles.
- Consolidated admin report with a per-site comparison (revenue, charged exits,
  average ticket, share of total) and a PDF/CSV-friendly export.

**Customer communication**

- Optional customer phone per vehicle; receipts and monthly-pass reminders can
  be shared as prefilled `wa.me` links (no provider, no cost).
- "Vehicle ready for pickup" notice for open sessions.
- Automated WhatsApp mode per site: messages are queued in `whatsapp_messages`
  and a service-role `whatsapp-dispatch` function sends approved Meta templates
  (receipt, pass expiry, ready) with retries; delivery metrics appear in the
  revenue report and the queue in `/diagnostics`.

**Notifications**

- In-app inbox + bell over Realtime (no configuration), with deep links by type
  (shift, monthly passes, vehicle history by plate).
- Background push: FCM for Android (`push-dispatch`) and Web Push with VAPID
  (`web/push-sw.js` + subscriptions table); both optional and safe no-ops when
  unconfigured.

**Administration**

- Admin users page with create, role/active changes, PIN reset and delete;
  `admin-users` Edge Function enforces last-admin and self-delete protections.
- Audit log for reference data (categories, tariffs, vehicles, passes,
  settings, lots, memberships) and user actions, with actor, lot and changed
  columns; `/audit` filters by table/actor/date and exports PDF or CSV.
- Per-site settings (identity, contacts, business timezone, overstay hours, lost
  ticket fee, evidence retention, automated WhatsApp).
- `/diagnostics` panel: migrations, sessions/shifts with age warnings, pending
  payments, reservations, notification and WhatsApp backlogs, storage usage and
  client error reports (stack + context).

**Operations**

- Nightly backup (`backup.sh`) of database + Storage, guarded restore
  (`restore.sh`) and a **safe restore drill** (`restore-drill.sh`) that restores
  into a scratch database and compares schema, RPCs, RLS policies, grants, row
  counts and the storage archive.
- Retention jobs: expired reservations, stale notifications, client error
  reports, audit log and WhatsApp queue; idempotency purge.
- Healthcheck (`healthcheck.sh`) with exit code + optional webhook alert, and a
  diagnostics snapshot (`diagnostics.sh`/`diagnostics.sql`).
- Secret hygiene script (`check-secrets.sh`), host-side PIN rotation
  (`rotate-pin.sh`) and a rotation/leak runbook.
- Structured JSON logs in every Edge Function (one line per request).

### Changed

**UI/UX**

- Check-out and check-in lists show how long each car has been parked, and
  check-out flags stays over 24 h.
- Monthly passes show a status chip (active/upcoming/expired) and sort active
  passes first, then upcoming, then expired.
- Creating a vehicle confirms it with a snack that offers to register its
  check-in straight away.
- Creating, deleting or collecting a monthly pass and creating or cancelling a
  reservation confirm with a SnackBar and a screen-reader announcement.
- New reservations offer quick holds (+2 h, +4 h, end of day) next to the
  date picker.
- Monthly passes that are expired or end within a week show a "Renew 30 days"
  action (extends from the day after the end, or from today when expired,
  keeping the amount) with a confirmation.
- On wide screens the home no longer repeats the management shortcuts (the
  sidebar lists them) and clips the sidebar while it animates open/closed.
- The web shell uses a **collapsible side navigation** (persisted per device)
  with the brand, Operación/Gestión groups, and a footer carrying the active
  site and the signed-in user; page content widens to 1080 px on desktop.
- The multi-site indicator is now a compact chip in the home content (it used
  to be a full-width strip above the app bar that read like a notification).
- The home app bar picks the device appearance (system / light / dark); the
  choice is stored locally and survives restarts.
- The ticket QR keeps its full matrix and quiet zone (the modules were clipped
  by the padded canvas) and is now verified by rendering + decoding it in a
  widget test.
- The home occupancy figure counts the **configured spaces** (cars+pickups and
  motos; trucks/buses excluded), the check-in dropdown disables a category only
  when its whole group is full, and on wide screens the cars-inside list moves
  to a **side panel**.
- The home dashboard is reorganized: the **Entrada/Salida actions come first**,
  the KPIs (occupancy, capacity, today, shift) sit in a two-column responsive
  grid under a "Summary" label, cards use tinted icon headers, and the
  management shortcuts are a two-column tile grid. A capacity card (below)
  shows the configured spaces.
- The home is a real dashboard: a **capacity card** (cars/pickups, motorcycles
  and keys: inside vs. limit, with bars) and a **cars-inside list** with plates,
  elapsed time, pass/photo hints and "See all" to check-out.
- The home capacity card summarizes active holds (and how many expire within
  two hours) with a shortcut to the reservations screen for admins; the
  check-in screen shows the plate's active hold and can cancel it when the
  customer does not arrive.
- The home capacity card shows spots on hold (active reservations) next to
  the occupied ones (`0050`).
- Active reservations consume the configured **group spaces** too: a site
  cannot promise more spots than it has and a walk-in cannot take a promised
  one (`0049`).
- Ajustes gains the site's **space configuration**: spaces for cars and
  pickups (shared), spaces for motorcycles and the maximum number of cars that
  may leave their keys (`0` = no limit). The check-in form has a "Leaves the
  keys" switch, the list shows it, and the server enforces the three limits
  (`ParkingFullError`/`KeysFullError`); trucks and buses are not limited.
- The check-in category dropdown shows the **remaining spaces** of the group
  (held spots included) next to each option, so the operator knows before
  choosing.
- Check-out shows a **keys** chip on cars that left them, and
  `evidence-archive.sh` honors the gateway port from `.env`.
- The check-in "vehicles inside" widget is an **accordion** with the count:
  each car offers its receipt (QR + print) and **Mark exit**, which jumps to
  check-out with that plate.
- Admins can see the cars still inside from check-out and **reprint their
  entry ticket** (QR + Imprimir) from each row, for a lost or damaged ticket.
  The row subtitle wraps its chips and shortens the elapsed time on phones.
- Check-in shows the **ticket with its QR as soon as the entry is registered**
  (with Imprimir right there), on screen, in the PDF and on thermal printers. At the exit, the app's
  camera scan opens that session's payment dialog; a USB QR reader can type the
  plate into the search field and Enter opens it too. On phones the scanner is
  a **live camera preview** (`mobile_scanner`) that detects the QR
  automatically and closes itself; web keeps the photo/USB-reader path. The
  photo decoder is pure Dart (`zxing2`) and works offline.
- The shell's WhatsApp shortcut is now a **QR scan shortcut** that reads a
  receipt and opens its check-out (with `/check-out?scan=PLATE`).
- Check-out shows the shared empty state (no cars inside, or no plate match)
  and a "Clear search" action on a miss.
- Leaving the settings form with unsaved edits asks before discarding them.
- Empty users/vehicles/monthly-pass lists offer their first action (add) right
  in the empty state instead of only the FAB.
- The users list filters by role (All / Admin / Operator) and monthly passes
  have a plate search (pending payments included), both with a no-match state.
- Empty lists (reservations, sites, audit) use the same friendly empty-state
  component instead of bare text. Reservations sort by expiry and flag holds
  that lapse within two hours with a "expires in …" warning chip, and each
  reservation opens check-in with its plate already prefilled.
- The home "today" card shows a quiet-day message instead of a row of zeros
  before the first movement, with a cross-fade between both states.
- Vehicles list has a server-side plate search (debounced), a no-match state
  and keeps the term when refreshing.
- Reports have quick ranges (Today / 7 days / 30 days) next to the calendar
  picker, and picking a custom range clears the preset.
- Shared `SearchField` (vehicles and check-out): type-to-search autofocus on
  web/desktop, a clear button and `Esc` to reset. `Ctrl/Cmd+K` focuses the
  search of the current screen from anywhere in the app.
- Screen readers announce successful check-ins and check-outs.
- Check-in warns inline when the plate is already inside, before submitting.
- Check-in remembers the last plate and offers a one-tap "repeat entry" chip;
  plate fields normalize while typing through the shared `PlateInputField`
  (uppercase, no blanks) and cap at the 20-char column width.
- The occupancy bar honours `reduce motion` (fills instantly), and the same bar
  plus the monthly-pass status chip animate their changes, while
  vehicle/reservation rows fade-slide in once when a list appears (disabled
  under `reduce motion`).
- Closing a shift whose counted cash differs from the expected amount asks for
  confirmation, showing the difference.
- Shift cash actions (open, close, movement, correction) confirm with a
  SnackBar and a screen-reader announcement instead of happening silently.
- An open session in the vehicle history offers "Cobrar en caja", opening
  check-out filtered by that plate.
- The check-out receipt offers "Nuevo cobro", which clears the search and
  refocuses it so the next car can be charged without leaving the screen.
- The check-out list flags cars covered by an active monthly pass, so the
  operator knows the stay is free before opening the payment dialog (`0046`).
- Check-out remembers the last payment method and preselects it (a pass only
  preselects "monthly pass" when the session is actually covered).
- Reports compare the selected period with the previous, equally long one:
  a signed **% variation** plus the previous total, hidden when that window
  cannot be loaded. The exported PDF carries the same comparison, and the CSV
  button copies a spreadsheet-ready dump (raw numbers, one row per figure).
- Check-out shows the **estimated fare before charging**
  (`rpc/check_out_preview`) and "monthly pass: no charge" when a pass covers the
  stay; a failed preview still opens the payment dialog.

- The app selects the active lot **before** exposing an authenticated session,
  so the first request already carries `x-lot-id`.
- Printed receipts (PDF and thermal) follow the app language via
  `ReceiptLabels`; ticket numbers include the site code (`TCK-<LOT>-000123`).
- List screens use skeleton loaders that honour the reduce-motion setting.
- Reports accept an "all sites" view for platform admins.
- Check-in with evidence photos works again on a real device: uploads are
  insert-only (the evidence SELECT policy only exposes a photo after
  `check_in` records it), and a replayed upload accepts the existing object.
- New app mark: dark asphalt badge, chunky safety-yellow "P" and a hazard
  curb; it ships as the Android launcher icon, the web/PWA icons and favicon,
  and the login header fallback until a site uploads its own logo. Regenerate
  with `python3 tool/generate_branding.py` (Pillow).
- Hive initializes before the Supabase boot, so a **fresh Android install**
  can open its boxes (the cached-session cleanup used to throw `HiveError` on
  first launch; web was unaffected).
- `restore.sh` now runs `pg_restore` as `supabase_admin` (restoring as
  `postgres` silently lost every grant).

### Fixed

- Per-site branding no longer overwrites another site's logo, and branding
  reloads when the active site changes.
- Evidence downloads work after the mandatory-lot-header change: Storage cannot
  forward `x-lot-id`, so the bucket policy uses a membership-based helper.
- Capacity holds are released when they expire instead of blocking a lot
  forever.
- The overstay cron evaluates every site with its own threshold instead of a
  single implicit lot.
- Zoned date boundaries are consistent across billing, reports and KPIs.
- Settings, notifications, categories, tariffs and passes caches are keyed per
  site, so offline devices never mix two sites.

### Security

- Row Level Security on every table; writes go through `security definer` RPCs
  that derive the actor from `auth.uid()`.
- GoTrue-only auth: 6-digit PIN minimum enforced server-side, signup disabled,
  `/token` rate-limited by client header.
- Evidence objects readable only through a session of a lot the user belongs to.
- Service-role key confined to Edge Functions/cron; never in the client.
- Audit trail never stores secrets (`pin_hash` is stripped).
- Secret rotation and leak-response runbooks, plus a hygiene checker in CI docs.

### Operations & CI

- CI runs Flutter analyze/tests/web build, compose validation, the SQL/RLS
  regression suite, and a real-stack job (backup + restore drill + API e2e +
  Flutter↔Supabase e2e) on `main`, `feature/**` and PRs.

### Documentation

- `docs/`: environment guide (EN/ES), quickstart, local and cloud setup,
  architecture and infrastructure diagrams (Mermaid), database ER/catalog,
  restore and secrets runbooks, and a durable agent memory.
- OpenSpec capability specs with the multi-site change archived.

### Tests

- 785 Flutter tests (unit/widget/cubit/router/a11y) across 109 files, plus one
  integration test that runs only against a live stack.
- SQL/RLS/RPC regressions covering capacity, shifts, discounts, passes,
  reservations, multi-site isolation, audit, diagnostics and retention.
- `flutter analyze` reports **zero errors, zero warnings** and only SDK
  `deprecated_member_use` infos from the pinned beta channel.

### Cloud helpers

- `supabase/apply-cloud.sh` applies every migration to a hosted project and
  `supabase/create-cloud-operator.sh` creates a kiosk user through the Admin
  API with a secret key; `docs/setup-cloud.md` documents the hosted checklist
  (empty project → `PGRST205`/`invalid_credentials`).

## Database migrations

Migrations are append-only and applied in filename order by `supabase-migrate`.

| Range | Area |
|---|---|
| `0001`–`0004` | Core schema, auth trigger/RLS, storage buckets, reference seed |
| `0005`–`0007` | Business RPCs, public branding, RLS tightening, domain constraints |
| `0008`–`0010` | Notifications, payments/overstay, vehicle history |
| `0011`–`0013` | Capacity + discounts + shifts, shift RPCs, pass renewal |
| `0014`–`0018` | Idempotency purge, discount audit, pass charges, backfill, shift adjustments |
| `0019`–`0022` | Lost ticket, vehicle notes/blacklist, reservations, Web Push |
| `0023`–`0026` | Multi-site schema, lot-scoped RLS/RPCs, offline replay, member listing |
| `0027`–`0032` | Per-lot branding, retention, shift filters, header contract |
| `0033`–`0038` | Evidence retention, storage membership, diagnostics, audit export, report comparison, home KPIs |
| `0039`–`0044` | Site comparison fields, ticket reprint, customer phone, WhatsApp queue/report |
| `0045`–`0059` | Check-out preview, pass flag, capacity groups, reservations consuming group capacity, reserved counts, hold counters, space board, fare breakdown, out-of-service spaces, live activity notifications, physical spot map and its editor |
| `0060`–`0073` | Bay capacity, records log, video evidence, policies, card type, cash received, billing integrity (hour allocation, lost ticket, closed-at), shift integrity |
| `0074`–`0086` | Statement timeouts, vehicle update grant, version guard, evidence retention, scale indexes, audit search, setup checklist, records evidence |
| `0087`–`0096` | Public booking (availability, holds, notifications, cancel/lookup, prices, grace, WhatsApp), purge |
| `0097`–`0103` | Reservation listing/reminders, reports, branding cover, period comparison, row versions, waitlist, public booking protection |
| `0104`–`0111` | Pass lot scope, occupancy forecast, cash anomalies, customer feedback |
| `0112`–`0114` | Online payments: settings/columns, `payment_intents`/`payment_events`, settlement rule, service RPCs, check-out/preview/summary/shift/report integration |
| `0115`–`0116` | Pass auto-renewal: settings/`pass_renewal_offers`/WhatsApp columns, reminder job, public page, renewal settlement |
| `0117`–`0119` | Merchant agreements: schema/credentials, `fare_quote` + hooks, validations, public page, settlement, check-out lines |
| `0120`–`0121` | Dynamic pricing: rules, session/hold locks, triggers, hook, quote/simulation/impact RPCs, availability price keys |
| `0122`–`0123` | Loyalty rewards: program settings, accounts/rewards/visits/adjustments, closed-session trigger, reward hook, status/settings/adjust/reverse/expiry RPCs, report and members list |
| `0124`–`0125` | Electronic invoicing: fiscal settings/resolutions/documents, numbering, issuance, outbox, credit notes, sweeper, admin list |
| `0126` | Shared AI platform: features, per-lot limits, request/token ledger, budget RPCs and retention |
| `0127` | Damage comparison: exit evidence phase, comparisons/findings, begin/get/review, service-role store/fail and retention |
| `0128`–`0129` | Device gateway: registry/events, admin + service RPCs, offline alerts, retention |

## Verification snapshot

Captured on 2026-10-24 against the local self-hosted stack:

| Check | Result |
|---|---|
| `flutter test` | 785 passed (+1 live-stack integration skipped) |
| `flutter analyze` | 0 errors, 0 warnings (only SDK deprecation infos) |
| `flutter build web --release` | OK |
| `supabase/tests/run.sh` | Passed (migrations + RPC/RLS regressions) |
| `supabase/tests/e2e.sh` | Passed (login → check-in → check-out → report → history) |
| Flutter↔Supabase integration test | Passed |
| `healthcheck.sh` | No failures |
| `restore-drill.sh` | Passed (backup restorable) |

## Notes

- Targets Android and Web (no iOS target in the repo).
- Receipts are internal only; there is no electronic invoicing.
- Currency is COP (no decimals); UI is Spanish by default with English
  translations at parity.
- FCM/VAPID/Meta credentials are operator-provided; the repo ships safe no-op
  behavior without them.
