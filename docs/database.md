# Database

PostgreSQL 17 is the source of truth: tables, constraints, RLS policies,
`security definer` RPCs and triggers. The schema is owned by
`supabase/migrations/*.sql` (append-only, applied by `supabase-migrate`).

## 1. Entity–relationship overview

```mermaid
erDiagram
  parking_lots ||--o{ lot_members : "has"
  users ||--o{ lot_members : "belongs to"
  parking_lots ||--|| parking_settings : "branding"
  parking_lots ||--o{ categories : "owns"
  parking_lots ||--o{ tariffs : "owns"
  parking_lots ||--o{ parking_sessions : "hosts"
  parking_lots ||--o{ shifts : "hosts"
  parking_lots ||--o{ monthly_passes : "hosts"
  parking_lots ||--o{ category_reservations : "holds"
  parking_lots ||--o{ parking_spots : "maps"
  parking_spots ||--o{ parking_spot_events : "logged in"
  users ||--o{ parking_spot_events : "changes"

  categories ||--o{ tariffs : "priced by"
  categories ||--o{ vehicles : "classifies"
  categories ||--o{ category_reservations : "reserved in"
  categories ||--o{ parking_sessions : "prices the stay"

  vehicles ||--o{ parking_sessions : "parks"
  vehicles ||--o{ monthly_passes : "subscribes"
  users ||--o{ parking_sessions : "operates"
  users ||--o{ shifts : "opens"
  users ||--o{ notifications : "receives"
  users ||--o{ device_tokens : "registers"
  users ||--o{ web_push_subscriptions : "subscribes"

  parking_sessions ||--o{ evidence_photos : "has"
  parking_sessions ||--o| session_feedback : "rated by"
  parking_lots ||--o{ session_feedback : "collects"
  shifts ||--o{ parking_sessions : "reconciles"
  shifts ||--o{ cash_movements : "records"
  shifts ||--o{ shift_adjustments : "corrected by"
  shifts ||--o{ monthly_pass_payments : "collects"

  monthly_passes ||--|| monthly_pass_payments : "charged once"
  monthly_passes ||--o| monthly_passes : "renews"

  parking_lots ||--o{ payment_intents : "bills"
  parking_sessions ||--o{ payment_intents : "paid by"
  payment_intents ||--o{ payment_events : "confirmed by"

  monthly_passes ||--o{ pass_renewal_offers : "offered by"
  pass_renewal_offers ||--o| payment_intents : "paid by"

  parking_lots ||--o{ merchants : "agrees with"
  merchants ||--|| merchant_credentials : "authenticated by"
  merchants ||--o{ merchant_validations : "grants"
  parking_sessions ||--o{ merchant_validations : "validated by"

  parking_lots ||--o{ pricing_rules : "rules"
  pricing_rules ||--o{ parking_sessions : "locks at entry"

  parking_lots ||--o{ loyalty_accounts : "has members"
  parking_lots ||--o{ loyalty_rewards : "grants"
  parking_lots ||--o{ loyalty_visits : "records"
  parking_lots ||--o{ loyalty_adjustments : "corrects"
  parking_sessions ||--o| loyalty_visits : "explains"
  loyalty_rewards ||--o| loyalty_visits : "earned by"

  parking_lots ||--o| fiscal_settings : "configures"
  parking_lots ||--o{ fiscal_resolutions : "authorizes"
  parking_lots ||--o{ fiscal_documents : "issues"
  parking_lots ||--o{ fiscal_invoice_requests : "keeps"
  fiscal_resolutions ||--o{ fiscal_documents : "numbers"
  fiscal_documents ||--o| fiscal_documents : "credited by"

  parking_lots ||--o{ ai_limits : "limits"
  parking_lots ||--o{ ai_requests : "usage"
  ai_features ||--o{ ai_limits : "configures"
```

## 2. Tables

| Table | Purpose | Site-scoped |
|---|---|---|
| `parking_lots` | One row per site (`code`, `name`, `address`, `timezone`, `active`). | — |
| `lot_members` | Role per `(user, lot)`; drives the switcher and lot-admin checks. | — |
| `users` | Profile mirror of `auth.users` (username, display name, platform role, active). | no |
| `categories` | Vehicle category per site (`unique (lot_id, name)`) with optional capacity (0 = unlimited). | yes |
| `tariffs` | Hourly/daily/nightly/monthly amounts per category, with the night window; `(category_id, lot_id)` must match the category's lot (composite FK). | yes |
| `vehicles` | Global plate registry (category = default for the next check-in, color, brand, notes, blacklist, customer phone). A plate can park anywhere; a member reads only the vehicles with a visit, pass or reservation in the active lot, or registered by its admin (`registered_lot_id`, `0189`), and since `0184` a pass can only point at a vehicle its seller already reads. | no |
| `parking_sessions` | A stay: entry/exit, `category_id` (the category it entered with, `0178`), amount, payment method, discount audit, lost ticket, shift, lot, ticket number; `closed_recorded_at` is the server time of the check-out (the exit time may be an offline client time); `loyalty_choice` records the operator's reward choice (`redeem`/`skip`, NULL = automatic). | yes |
| `evidence_photos` | Check-in photos/videos (storage path per session, unique `file_path`). | via session |
| `session_feedback` | Customer survey: one row per closed session (`unique (session_id)`), rating 1..5 and an optional comment up to 500 characters. Written only by the public RPCs, read by the lot. | yes |
| `shifts` | Operator cash shift per site: opening float, counted cash, expected, difference. | yes |
| `cash_movements` | Withdrawals/deposits/adjustments inside a shift. | via shift |
| `shift_adjustments` | Audit of admin corrections to a closed shift. | via shift |
| `monthly_passes` | Pass period/amount, auto-renew flag, renewal link. | yes |
| `monthly_pass_payments` | Exactly one charge per pass (`pending`/`paid`/`waived`), collected into a shift. | yes |
| `category_reservations` | Capacity hold for a plate (`active`/`used`/`cancelled`/`expired`), with the public customer name/phone and `source` when created from `/reserve`. | yes |
| `parking_spots` | Physical bay per site: code, group (`car`/`moto`/`heavy`), grid cell and `active`/`out_of_service`; unique code and cell per lot. | yes |
| `parking_spot_events` | Maintenance history of a bay: status transition, optional reason, actor and timestamp; written by `save_parking_spot`, lot-scoped RLS. | yes |
| `parking_settings` (`car_capacity`, `moto_capacity`, `key_capacity`) | Per-site branding (name, address, schedule, contacts, police quadrant, logo version/path) + `country` (`CO`/`US`/`BR`), `currency` (`COP`/`USD`/`BRL`), `business_timezone`, `overstay_hours`, `lost_ticket_fee`, `evidence_retention_days`, online-payment switch/window/minimum. | yes |
| `payment_intents` | Frozen amount for a gateway checkout: `reference` (random `PM-…`), `amount`, `currency` (COP only), `gateway` (`wompi`), `status` (`pending`/`approved`/`declined`/`voided`/`error`/`expired`), transaction id/method, `expires_at`, `paid_at` (when the customer paid; starts the grace window) and `approved_at` (when it was credited; used by the reports). Written only by the service RPCs. | yes |
| `lot_devices` | Per-lot hardware: kind, name, key prefix + SHA-256 hash, enabled, last seen/sequence/status, firmware, rate window, offline marker. No API grant (the hash never leaves the definer RPCs). | yes |
| `device_events` | Device audit trail: registration, rotation, rename, enable/disable, delete, online/offline, auth failures and rejected requests. Admin-read only; no audit trigger on `lot_devices`. | yes |
| `damage_comparisons` | One advisory comparison run per session (run number, status, overall verdict, summary, quality, model, counts, error). Written by the service role only. | yes |
| `damage_findings` | One possible finding per comparison: zone, description, classification (`pre_existing`/`new`/`uncertain`), categorical confidence, downgrade marker, photo ids and the human review (status/note/reviewer/time). Audited on update. | yes |
| `ai_features` | AI feature registry: `admin_only` and the default daily request/token caps. Seeded with `report_assistant`. No API grant. | — |
| `ai_limits` | Per-lot override of the daily request/token budget, audited. | yes |
| `ai_requests` | Operational AI usage ledger: feature, actor, status, model, token counters, tool calls, duration, error code, business day. Never stores question/answer text. | yes |
| `fiscal_settings` | Per-site fiscal switch (`off`/`on_request`/`always`), issuer NIT/legal name/municipality, tax regime and one tax rate in basis points. Prices are tax-inclusive. | yes (PK) |
| `fiscal_resolutions` | Authorized numbering range per document type (`pos`/`invoice`/`credit_note`), prefix, validity, `next_number`; one active per `(lot, type)`. | yes |
| `fiscal_documents` | The outbox and the legal record: number, source, snapshot amounts/tax, optional customer PII, status/attempts/backoff, provider id, CUFE/QR, rejection/void. Immutable once numbered. | yes |
| `fiscal_invoice_requests` | Customer typed for an invoice that is not issued yet, one row per source (`0186`). Personal data: deleted when the source gets a document, or 30 days after the last change. | yes |
| `loyalty_accounts` | Counter per `(lot, plate)`: progress, earned/redeemed totals and the last counted day. Created lazily by the closed-session trigger. | yes |
| `loyalty_rewards` | One reward: snapshot of kind/max/fixed at earn time, `available`/`redeemed`/`expired`/`reversed`, earning and redeeming session, redeemed amount and expiry. Audited. | yes |
| `loyalty_visits` | Ledger of closed sessions: counted, skipped (with reason) or reversed, amount, progress before and the reward it earned. Unique per session. | yes |
| `loyalty_adjustments` | Manual progress corrections: signed delta, reason, actor and progress after. Audited; bounded so it cannot mint a reward. | yes |
| `pricing_rules` | Dynamic-pricing rule: name, active, priority, vehicle group, occupancy band, weekday mask, local window, multiplier bps, flat surcharge. Audited; admin RPCs only. | yes |
| `merchants` | Agreement of the lot: name, one benefit rule (`free_minutes`/`percentage`/`fixed_amount` + optional per-validation cap), billing mode, daily/monthly caps, `active`, `credentials_version`. Audited. | yes |
| `merchant_credentials` | SHA-256 `token_hash`, bcrypt `pin_hash`, failure counter, lock. RLS on with no policy and no grant: only the definer RPCs read it. | via merchant |
| `merchant_validations` | One row per (merchant, session): source, actor, `status` (pending/applied/forfeited/revoked), `terms` snapshot, `amount`, timestamps and revoke reason. | yes |
| `pass_renewal_offers` | Token-keyed renewal offer (192-bit `token`, planned period/amount, `status` open/paid/expired/cancelled, `expires_at`, reminder counters, `renewal_pass_id`). The pass is created only when the offer is paid; one open offer per pass. | yes |
| `payment_events` | Idempotent webhook log: `unique (gateway, gateway_transaction_id, gateway_status)` plus `outcome` (`applied`/`ignored`/`unknown_reference`/`mismatch`/`late_closed`) and the raw payload. Service role only (RLS on, no policy). | via intent |
| `notifications` | Per-user inbox rows (type, title, body, data, read/pushed state, dedupe key). | optional |
| `device_tokens` | FCM tokens per user/device. | no |
| `web_push_subscriptions` | Browser push endpoints (endpoint + p256dh + auth). | no |
| `whatsapp_messages` | Queue of customer WhatsApp templates (`pending`/`sent`/`failed`, attempts, error, lot). | yes |
| `audit_log` | Admin audit trail: actor, action, table, entity, lot, changed columns (before/after). | via row |
| `client_error_reports` | Uncaught app errors (platform, message, stack, context) for support, `repeats` / `last_seen_at` for the same error (`0201`); platform admins read them. | no |
| `idempotency_keys` | Replay cache for write RPCs keyed by `Idempotency-Key`. `request_hash` binds the key to the payload of its first call (null = written before `0174`, not checked). | — |
| `schema_migrations` | Applied migration files. | — |

Conventions: money is `integer` minor units of the lot currency (COP pesos, USD/BRL cents); timestamps are
`timestamptz` with the display timezone from `parking_settings.business_timezone`;
statuses are `text` with a `check` constraint; `lot_id` is `not null` everywhere
except `notifications` (global alerts).

## 3. RPC catalog

All RPCs are `security definer`, derive the actor from `auth.uid()`, and are
granted to `authenticated` only.

**Check-in / check-out**
`check_in` (incl. `p_left_keys`, `p_spot_id` and optional `p_videos`; notifies
the lot's members), `create_reservation` (holds consume group
capacity), `check_out` (notifies the lot's members; `p_card_type` required for cards,
stored in `parking_sessions.card_type`; `p_cash_received` stored with the change
in `cash_received`/`cash_change`), `check_out_preview` (amount +
billing breakdown + `lost_ticket_amount`),
`open_sessions_view` (`has_pass`, `left_keys`), `evidence_photos.kind`
(`photo`/`video`) with `duration_seconds`, `capacity_snapshot`
(`car_open/capacity/available/out_of_service/reserved`, motos, keys,
active/expiring holds),
`slot_board` (capacities, sessions, holds and out-of-service counts for the
visual board), `usable_capacity` (capacity - out of service, `0` = no limit),
`calculate_fare` (wrapper) and `fare_breakdown` (single source of truth for the
money: day/night hours, rates, daily cap, elapsed time),
`lost_ticket_amount` (internal; `greatest(fare, lot lost_ticket_fee | daily
tariff | 0)`),
`open_shift` (with the same `p_idempotency_key` as the other shift writers),
`vehicle_history`, `update_vehicle_flags` (notes, blacklist, owner name + phone)
and `update_vehicle_details` (category, color, brand, owner name + phone; a
category also corrects the open session of the lot that owns the category; a
lot admin edits only a vehicle their lot served — a session, pass or
reservation — and the direct UPDATE on `vehicles` is revoked; the RPC keeps
the `version` check).
`search_vehicles(p_query, p_limit, p_offset)` (`0185`) backs the vehicle registry
and the pass picker: plate, owner name or phone contains the term (wildcards are
literal), ordered by id, `{total, items}`, 1000 rows per page at most. It is
SECURITY DEFINER because `vehicles_read` calls a function per row and keeps the
trigram indexes from being used; it repeats the scope of
`vehicle_in_current_lot` as plain subqueries, so **change both together**
(`supabase/tests/vehicle_scope_test.sql` compares them for every role). Older
apps keep reading the table through the policy.
`can_read_lot(lot_id)` backs the notifications RLS for Realtime (no lot header
there).

**Physical map**
`parking_spots` (`code`, `group_name`, `grid_row`, `grid_col`, `status`;
unique code and cell per lot), `parking_spot_events` (status transitions with
actor, reason and timestamp; lot-scoped RLS, written by `save_parking_spot`),
`parking_sessions.spot_id` (one open session per bay), `save_parking_spot`,
`delete_parking_spot`, `assign_session_spot`, `list_spot_events`,
`category_group(name)`, `spot_target_capacity(lot, group)`; a group with spots
limits check-ins and holds to its active bays, and `save/delete_parking_spot`
keep the drawn bays equal to the configured capacity (`0` = no limit).
`capacity_snapshot` returns `car_target_capacity`/`moto_target_capacity` (raw
settings) beside the derived `car_capacity`/`moto_capacity`.

**Billing and reports**
`report_revenue` (active lot), `report_revenue_all` (platform admins),
`report_occupancy`, `occupancy_snapshot`, `dashboard_today` (home KPIs),
`dashboard_trend` (home 7-day series), `report_hourly_traffic` (entries/exits
per hour), `report_whatsapp` (customer message delivery).

**Legal policy**
`parking_settings.legal_policy` (template), `default_legal_policy()`,
`reset_legal_policy()` (lot admin), `public_lot_profile(lot_id)` (anon:
identity, contact, policy).

**Public evidence**
`public-evidence` Edge Function (service role): verifies a session + plate and
returns 1-hour signed URLs for that session's photos/videos (no login; the
plate is the key).

**Branding**
`set_branding_logo(path)` / `set_branding_cover(path)` (lot admin) store the
logo and the wide cover of the public page; `public_availability` ships
`logo_path` and `cover_path` to the anonymous page (public `branding` bucket).

**Reservation notices**
`cancel_reservation(id)` (operator) marks the hold cancelled and, for a public
hold with a phone and automated WhatsApp, queues `reservation_cancelled`.

**Reservation reminders**
`notify_expiring_reservations(window)` queues a `reservation_reminder`
WhatsApp for public holds ending inside the window (default 60 min) when the
lot has automated WhatsApp on, and stamps `reminder_sent_at` (idempotent).

**Customer feedback** (`0111`)
`public_feedback_session(session, plate)` (anon) returns the lot name,
`rateable`, `rated` and the stored rating, or `null` when the session does not
exist or the plate does not match; `public_submit_feedback(session, plate,
rating, comment)` (anon) requires a closed session matching the plate, trims the
comment, stores one row and raises `InvalidDataError`, `SessionNotFoundError`
or `FeedbackAlreadyError`. `feedback_summary(p_days)` (`require_admin()`,
lot-scoped, business timezone, 1..365 days) returns `total`, `average_x10`,
`closed_sessions`, `response_rate_bp`, `low_count`, the five-bucket
`distribution` and the newest 20 rows. The survey link is built by the client
(`APP_URL`); no edge function is involved.

**Cash anomalies** (`0110`)
`cash_anomalies` (rule, severity, dedupe key, subject/shift/session, details,
open/acknowledged/dismissed, resolver and note) and `anomaly_settings` (the
thresholds, admin-only RLS). Rules: `anomaly_rule_shift_shortage`,
`lost_ticket_rate`, `post_close_adjustment`, `zero_charge`,
`short_lost_ticket`, `discount_rate`, `shift_open_long`, `session_open_long`,
all revoked from the API roles and driven by `detect_cash_anomalies()` (summary
notification to admins) and `purge_cash_anomalies(p_days)`. Review RPCs:
`list_cash_anomalies`, `resolve_cash_anomaly`, `get_anomaly_settings`,
`set_anomaly_settings` (lot admin). `anomaly_zero_charge_excluded(session)` is
the extension point later changes redefine to explain a zero charge.

**Occupancy forecast** (`0109`)
`occupancy_profile` (lot, group, weekday, hour → median + samples + computed_at)
and `forecast_settings` (enabled, history weeks, minimum samples, decay, full
threshold, public visibility; audited). Helpers: `group_capacity`,
`occupancy_grid` (hourly net occupancy from sessions, 72 h cap),
`refresh_occupancy_profile` (median per cell, six-hour throttle, job entry
point), `forecast_compute` (blend + clamp + `full_at` + confidence) and
`public_forecast_block` (aggregates only). Public RPCs: `occupancy_forecast`
(any member), `occupancy_forecast_backtest` and `get/set_forecast_settings`
(lot admin). `public_availability` is a wrapper over `public_availability_base`
that adds the `forecast` key.

**Booking waitlist** (`0106`, `0107`)
`reservation_waitlist` holds the turns (`status` waiting/offered/claimed/
expired/left/cancelled, `wait_until`, `hold_minutes`, `offer_until`,
`reservation_id`) with a partial unique index per plate and lot and a FIFO
index; `waitlist_kicks` records a group whose dispatch could not take its lock
and is drained by `waitlist_dispatch_all()`. An offer is a normal
`category_reservations` row with `source = 'waitlist'`; claiming flips it to
`public`. RPCs: `public_waitlist_info`, `public_join_waitlist`(+`_verified`),
`public_waitlist_lookup`, `public_claim_waitlist`, `public_leave_waitlist`,
`list_waitlist`, `desk_claim_waitlist`, `desk_remove_waitlist`,
`set_waitlist_settings`, and the jobs `waitlist_expire`,
`waitlist_dispatch_all`, `purge_waitlist`. Triggers on session closed, hold
released, bay back in service and capacity raised call the try-lock dispatch.
`report_reservations` counts the queue in a `waitlist` block and excludes
unclaimed offers from the booking counts. Since `0196` the jobs work group by
group (`waitlist_expire_group`, internal): group lock, turns, holds, the order of
`check_in`. An error rolls back only its group and leaves a `WARNING` in the log
of the job; two overlapping runs do not wait for each other. Since `0202` a
check-in closes the turn of its plate in that lot (trigger
`trg_waitlist_session_opened`): `offered` becomes `claimed`, `waiting` becomes
`left`. The trigger never waits for a turn (`skip locked`), because `check_in`
already has the holds; `waitlist_expire_group` closes what it skipped.

**Row versions (offline conflict resolution)**
`vehicles`, `tariffs`, `categories` and `parking_settings` carry `version`
(bumped by `row_version_guard()` only when the row really changes).
`set_row_version_policy(required)` (lot admin, needs `min_app_version`) turns on
`row_version_enforcement`: a direct table write without the `x-versioned-write`
header is refused with `VersionRequiredError`; `/rpc/*` paths are exempt.

**Period comparison**
`report_period_comparison(months, as_of)` (admin, lot-scoped, business
timezone): the trailing 1..24 calendar months, each with `current`,
`previous_month` and `previous_year` windows (revenue, entries, exits,
`avg_ticket`, `avg_stay_minutes`, `pass_revenue`, reservations/used), plus
`is_partial` for the running month and `covered` per window (the lot existed
before it). Indexes `ix_sessions_lot_exit_closed`, `ix_pass_payments_lot_paid`
and `ix_reservations_lot_from` back it.

**Reservations report**
`report_reservations(from, to)`: holds created in the window (business
timezone), split by `source` (`public`/`app`) and `status`, plus
`used_public` for the web conversion.

**Public booking**
`public_availability(lot_id)` (anon: identity + per-category availability and
hourly tariff, no plates), `create_reservation` (staff; one active hold per plate
since `0196`: message `ReservationLimitError`, hint `ReservationExistsError`),
`public_create_reservation(lot, plate, category, until, name,
phone)` (anon: name required, phone must be a Colombian mobile — 10 digits
starting with 3, optional +57 —, 10-min..24-h window, one active hold per
plate, two per phone, shared capacity check) and
`reservation_capacity_check(lot, category, plate)` (staff; raises
`VehicleAlreadyInsideError`), `public_capacity_check(lot, category)` (public
booking and waitlist, `0182`: answers about space only, never about the plate),
`public_cancel_reservation(lot, reservation_id, plate, phone)` (anon: only
public holds, all three values must match, sets `status = 'cancelled'`) and
`public_reservation_lookup(lot, reservation_id, phone)` (anon: the active
public hold for that code + mobile, or `null`) and
`list_active_reservations()` (authenticated: the lot's active holds with the
category name and an `in_grace` flag; it applies `reservation_grace()`, so the
app never re-implements the window)
(shared by the operator and public paths; holds count until
`reserved_until + reservation_grace(lot)`, the `parking_settings
.reservation_grace_minutes` value — 0..120, default 15, `0` disables it). `category_reservations` also stores
`customer_name`, `customer_phone` and `source` (`app`/`public`); the constraint
`category_reservations_public_contact_check` keeps public rows from existing
without a name and a 10-digit mobile. A public hold also inserts a
`public_reservation` notification for every active member of the lot
(`user_id`, `lot_id`, `data.reservation_id`), deduplicated per reservation,
and — when `parking_settings.whatsapp_auto` is on — a `reservation_confirmed`
row in `whatsapp_messages` (params: name, plate, until, lot) for
`whatsapp-dispatch` to send.

**Records**
`session_records(plate, limit, offset, from, to)`: lot-scoped session log
(entry, exit, duration, amount, status, evidence count) with a partial plate
filter, an inclusive business-date range and a total; powers `/records` and
its exports.

**Shifts and cash**
`open_shift`, `current_shift`, `close_shift`, `add_cash_movement`,
`shift_totals`, `list_shifts` (limit + date range), `adjust_shift`.
Since `0191` a withdrawal above `shift_totals.expected_cash` is refused for every
role: message `InvalidCashMovementAmount`, hint `WithdrawalExceedsCashError`,
detail = what is available (minor units, never below 0). It takes the shift row
`for update`, so it waits for sales and other withdrawals; deposits and
adjustments keep `for share`.

**Monthly passes and payments**
`pending_pass_payments`, `register_pass_payment`, `renew_monthly_passes`,
`create_pass_payment` (trigger), `notify_expiring_monthly_passes`.
`pass_payment_receipt(pass)` (`0200`, read-only, lot admins): what the printed
receipt says, or null while the pass is not paid. `paid_at_local` is a wall clock
in `business_timezone`. The period is the one that was paid: a manual renewal
moves the dates of the same pass, so they come from `audit_log`; for a payment
older than its 365 days they are null unless the pass still starts on the due
date. `voided` is true when the gateway voided the online payment and no other
approved one of the same offer covers it. `paid_pass_period` is internal.

**Capacity and reservations**
`create_reservation`, `cancel_reservation`, `expire_reservations`,
`enforce_category_capacity` (trigger), `set_session_category` (trigger) and
`category_in_lot(category, lot)` (internal; the category, or the one with the
same name in that lot, or the category itself).

**Sites and users**
`my_lots`, `list_lots`, `create_lot`, `update_lot`, `set_lot_member`,
`list_lot_members`, `set_branding_logo`, `lot_setup_status` (home checklist:
categories, active tariffs, capacity/bays, address + phone).

**Audit**
`list_audit_log` (filters: limit, date range, table, actor username and
free-text search over entity, table, actor, plate and name; filters run
before the limit), `purge_audit_log`, `record_audit` (trigger on categories,
tariffs, vehicles, monthly passes, settings, lots and memberships).

**Customer messages**
`enqueue_whatsapp_message` (operators, only when the site enabled
`whatsapp_auto`), `purge_whatsapp_messages`.

**Diagnostics**
`diagnostics_snapshot` (counters, storage usage and the WhatsApp queue),
`list_client_error_reports` and `list_whatsapp_messages` (admin-only, last N
days).

**Notifications and push**
`mark_notifications_read`, `notify_session_event` (trigger),
`notify_backdated_exit` and `backdated_exits_notice` (internal, `0193`),
`notify_free_validated_exit`, `free_validated_exits_notice`,
`notify_exit_group` and `exit_group_notice` (internal, `0194`),
`notify_overstays`, `register_device_token`, `unregister_device_token`,
`save_web_push_subscription`, `delete_web_push_subscription`.

**Helpers / infrastructure**
`current_app_user_id`, `current_app_role`, `is_admin`, `require_app_user`,
`stored_write_result` (`0194`, read-only: what the caller's own idempotency key
stored, for an open stay of the active lot, or a paid pass charge if they are
its admin; null otherwise),
`is_lot_member`, `can_read_evidence`,
`require_admin`, `current_lot_id`, `lot_from_header`, `is_lot_admin`,
`require_lot_admin`, `resolve_lot`, `replay_idempotent`, `remember_idempotent`,
`claim_idempotent`, `purge_expired_idempotency`, `purge_stale_notifications`,
`purge_client_error_reports`, `report_client_error`,
`handle_auth_user` (trigger), `add_default_lot_member` (trigger).

**Idempotency payload hash (`0174`–`0176`).** The three idempotency helpers take
a trailing `p_hash` (default null). A key that comes back with another known
hash raises `IdempotencyKeyReusedError`; a null hash on either side replays as
before. Each RPC hashes `md5(jsonb_build_object(...)::text)` of its own
parameters, normalised as its body does (trimmed text, null = default):

| RPC | In the hash |
|---|---|
| `open_shift` | opening float |
| `add_cash_movement` | type, amount, reason |
| `close_shift` | counted cash, notes |
| `adjust_shift` | shift, counted cash, reason |
| `add_merchant_validation` | merchant, session |
| `register_pass_payment` | payment, payment method |
| `request_manual_barrier_open` (`0177`) | barrier, reason |
| `check_in` | plate, color, brand, left keys, spot |
| `check_out` | session, method, card type (card only), cash received (cash only), discount and its reason, lost ticket and its reason |

Check-in/out leave out what an outbox replay or the LPR gate may legitimately
change: client entry/exit time, `p_lot_id`, photos/videos and the check-in
category. A parameter added to one of these RPCs goes in the hash only if the
first attempt and every replay send the same value: a false mismatch
dead-letters an offline entry. Since `0180` both claim the key under its lock
(`claim_idempotent`): a retry sent while the first call runs waits and gets the
stored answer.

**Online payments (`0112`–`0114`)**
`session_settlement(session, at)` (internal) → `gross`, `paid`, `due`,
`grace_active`, `grace_until`, `enabled`, `min_amount`; since `0179` `gross` is
`amount_due` of `fare_quote` (price rule, merchants and reward included), so
the intent, the desk preview and the public page show one amount;
`create_session_payment_intent(session, plate)` (service role; plate-keyed,
5/hour);
`apply_payment_event(gateway, event)` (service role; idempotent; an approval
whose void arrived first is recorded as `voided_first` and never settles, `0181`);
`session_online_paid_at(session)` (internal; grace start after a void: the last
remaining payment that still leaves the stay fully paid, else null; runs on
`paid_at`);
`payment_event_time(occurred_at, created_at)` (internal; the gateway's payment
time, or `now()` when missing, unreadable, future or older than the intent, `0181`);
`settle_payment_intent(intent)` (internal; the only `kind` switch);
`payment_intent_status(reference, plate)` (anon; `null` on a mismatch);
`expire_payment_intents()`; `list_reconcilable_payment_intents(minutes)`
(service role; `pending`, `expired`, `declined` and `error` of the last 24 h, 50 per call, stamps
`payment_intents.reconciled_at` so the calls rotate, `0181`); `report_online_payments(start, end)` (lot admin);
`online_settlement_amounts(gross, paid, paid_at, exit, grace)` is the pure
grace-window rule (internal, immutable).

**Monthly pass auto-renewal (`0115`–`0116`)**
`queue_pass_renewal_reminders()` (cron) expires stale offers, deactivates
ended parents with a child and queues at most one reminder per pass/window;
`send_pass_renewal_link(pass)` (lot admin) queues the link now;
`public_pass_renewal(token)` (anon) returns the masked offer;
`create_pass_renewal_intent(token)` (service role; 5/hour);
`settle_pass_renewal(intent)` (internal) creates the child pass and marks its
charge `online`; `settle_payment_intent` delegates `kind = 'pass'`;
`report_online_payments` adds `kind`/`pass_id`; `queue_whatsapp_message` is the
internal dedupe-aware queue helper.

**Merchant agreements (`0117`–`0119`)**
`fare_quote(session, exit, discount, lost)` (internal) composes base fare →
`fare_pricing_step` → pending merchant lines → `fare_reward_step` → manual
discount; `save_merchant` / `list_merchants` / `list_active_merchants` /
`reset_merchant_credentials` / `delete_merchant` / `set_merchant_policy`;
`add_merchant_validation` / `revoke_merchant_validation`;
`merchant_portal(token)` (anon) and `merchant_validate(token, pin, plate)`
(anon; a wrong PIN returns JSON); `report_merchant_settlement(range)` (admin);
internal `create_merchant_validation`, `merchant_hash_token`, `merchant_summary`,
`rotate_merchant_credentials`.

**Dynamic pricing (`0120`–`0121`)**
`pricing_apply_detail` / `pricing_apply` (pure; computed in `bigint`), `pricing_group_capacity`,
`pricing_group_occupancy`, `pricing_rule_matches`, `pricing_identity_lock`,
`pricing_lock_for` (internal); triggers `trg_parking_sessions_pricing_lock`
(BEFORE INSERT: writes the lock; never blocks the entry),
`trg_parking_sessions_pricing_lock_guard` (immutable),
`trg_category_reservations_pricing_lock` (+ `_claim`);
`get/set_pricing_settings`, `list/save/delete_pricing_rule`,
`pricing_quote`, `pricing_session_lock`, `public_reservation_pricing`,
`pricing_simulate`, `report_pricing_impact`,
`pricing_decorate_availability`; `fare_pricing_step` is now the real hook.
`parking_sessions.pricing_delta` (`0197`) is the gross amount minus the plain
tariff, stored at the exit by `trg_store_pricing_delta` (never blocks it) and read
by `report_pricing_impact`. Exits before `0197` have none: `pricing_base_of`
(internal) undoes their own locked rule, exact up to `round_to`.

**Loyalty rewards (`0122`–`0123`)**
`loyalty_norm_plate` (pure), `loyalty_settings_json` (internal);
`fare_reward_step` is now the real hook (same signature), and
`trg_loyalty_session_closed` runs `loyalty_on_session_closed` after a session
closes (never raises); `loyalty_plate_status` (operators; counts only),
`get_loyalty_settings` / `set_loyalty_settings`, `adjust_loyalty_progress`,
`choose_loyalty_redemption`, `report_loyalty`, `list_loyalty_accounts`
(admin); `loyalty_reverse_visit` (internal, for a future void feature) and
`loyalty_expire_rewards` (service role, job).

**Electronic invoicing (`0124`–`0125`)**
`fiscal_amounts` (pure), `fiscal_customer` (validation), `fiscal_settings_json`,
`fiscal_resolution_json`, `fiscal_document_summary`, `fiscal_notify_admins`,
`next_fiscal_number` (row-locked, gap-free), `fiscal_document_payload`
(canonical provider-neutral JSON), `fiscal_create_document` (internal);
`fiscal_config`, `get/save_fiscal_settings`, `save/list_fiscal_resolutions`,
`issue_fiscal_document`, `request_fiscal_invoice` (keeps the customer; answers
`stored`, `documented`, `not_billable` or `not_enabled`, `0186`),
`list_uninvoiced_pass_payments` (`0187`), `fiscal_document_for_session`,
`list_fiscal_documents`, `retry_fiscal_document`, `request_credit_note`
(authenticated); `enqueue_pending_fiscal_documents` (cron; skips a source that
ever had a pos/invoice, so a credited one is reissued only by hand, `0182`;
issues the kept customers first, in `on_request` too, and reports each failure
through the internal `fiscal_issue_failed`, `0186`);
`claim_fiscal_documents` / `record_fiscal_result` (service role). The
immutability trigger `guard_fiscal_document` protects the number and money;
there is no delete grant.

**Shared AI platform (`0126`)**
`ai_default_limit` (internal), `ai_budget_reserve` (authenticates the caller,
enforces the lot budget under an advisory lock and inserts the reserved row),
`ai_usage_close` (service role; closes a reservation of that lot and feature,
false when it is already closed, `0183`), `ai_usage_record` (the same with the
caller's token; kept for older functions),
`ai_budget_status`, `set_ai_limit` (lot admin, audited) and
`purge_ai_requests` (internal, 30-day floor). The report assistant never writes
through these tables directly; the Edge Function uses the caller's JWT and only
closes its reservation with the service role.

**Damage comparison (`0127`)**
`evidence_photos.phase` (`entry`/`exit`); `add_exit_evidence` (idempotent, max
5); `begin_damage_comparison` (validates both sets, expires a stale pending
run, reserves the run number), `get_damage_comparison` (latest/requested run,
stale detection, reviewer name), `review_damage_finding` (note 3..400,
re-open admin-only, audited) and `purge_damage_comparisons` (internal; follows
`evidence_retention_days`). `store_damage_comparison` and
`fail_damage_comparison` are granted to `service_role` only: the Edge Function
holds the service key and nothing else does. `photo_count` now includes exit
photos.

**Device gateway (`0128`–`0129`)**
`max_client_clock_skew()`, `device_status`, `device_json`, `device_event`
(internal); `register_lot_device`, `rotate_lot_device_key`,
`update_lot_device`, `delete_lot_device`, `list_lot_devices`,
`list_device_events`, `set_device_offline_minutes` (lot admins);
`device_lookup`, `device_accept_request`, `device_record_auth_failure`,
`device_heartbeat` (service role); `notify_offline_devices`,
`purge_device_events` (jobs). Keys are generated with `gen_random_bytes` and
stored only as a SHA-256 hash; `lot_devices` has no audit trigger so the hash
cannot leak into `audit_log`. `device_log_rejection` (internal, `0204`) keeps one
`request_rejected` event per device, error and 10 minutes. The `device_offline` and `device_online` notices are
one per outage and admin (`0198`).

## 4. Access control (RLS)

| Table | Read | Write |
|---|---|---|
| `parking_lots` | any authenticated | via `create_lot` / `update_lot` (platform admin) |
| `lot_members` | own memberships or platform admin | via `set_lot_member` (platform admin) or `admin-users` |
| `users` | own profile or platform admin | via `admin-users` Edge Function (`admin_update_user`, `0202`); `on_auth_user_deleted` deactivates the profile of a deleted account (`0195`) |
| `categories`, `tariffs`, `monthly_passes` | active lot | RPC/table writes by lot admins of the active lot |
| `parking_sessions` | active lot | only through RPCs |
| `evidence_photos` | active lot | only through RPCs (rows deleted by `evidence-archive`) |
| `shifts`, `cash_movements`, `shift_adjustments` | own shift or lot admin, active lot | RPCs |
| `monthly_pass_payments`, `category_reservations` | active lot | RPCs |
| `parking_settings` (`car_capacity`, `moto_capacity`, `key_capacity`) | active lot; anonymous gets no row: the policy for the first lot reads `parking_lots`, which has no policy for `anon` | lot admins |
| `whatsapp_messages` | admins | `enqueue_whatsapp_message` / `queue_whatsapp_message` + the dispatcher |
| `session_feedback` | active lot | only the public RPCs (no client write grant) |
| `payment_intents` | lot admins of the active lot | service RPCs only (Edge Functions) |
| `payment_events` | nobody (RLS on, no policy, no grant) | `apply_payment_event` / service role |
| `pass_renewal_offers` | lot admins of the active lot | RPCs only (cron/admin/service) |
| `merchants` | active lot (staff need the desk picker) | RPCs (lot admins) |
| `pricing_rules` | lot admins of the active lot | RPCs (lot admins) |
| `loyalty_accounts`, `loyalty_rewards`, `loyalty_visits`, `loyalty_adjustments` | lot admins of the active lot (operators get counts through `loyalty_plate_status`) | definer RPCs only |
| `fiscal_settings`, `fiscal_resolutions`, `fiscal_documents` | lot admins of the active lot (no operator PII read) | definer RPCs only; no update/delete grant |
| `fiscal_invoice_requests` | nobody (RLS, no policy, no grant) | definer RPCs only |
| `ai_features` | nobody (RLS on, no policy, no grant) | seed only |
| `ai_limits`, `ai_requests` | lot admins of the active lot | definer RPCs only |
| `damage_comparisons`, `damage_findings` | active lot (RLS) | definer RPCs; the result writers are service-role only |
| `lot_devices` | nobody (RLS on, no policy, no grant) | definer RPCs only |
| `device_events` | lot admins of the active lot | definer RPCs only |
| `fiscal_documents` (service role) | — | `claim_fiscal_documents` / `record_fiscal_result` |
| `merchant_credentials` | nobody (RLS on, no policy, no grant) | definer RPCs only |
| `merchant_validations` | active lot | RPCs (desk/admin/public) |
| `notifications` | own rows, active lot (or global) | RPCs/triggers |
| `audit_log` | platform admins | triggers and the `admin-users` Edge Function |
| `device_tokens`, `web_push_subscriptions` | own rows | RPCs |

Evidence objects are special: Storage cannot forward `x-lot-id`, so the bucket
policy uses `can_read_evidence(name)` (security definer) and grants access when
the photo belongs to a session of a lot the user is a member of.

The active lot comes from `current_lot_id()`: the **mandatory** `x-lot-id`
header validated against `lot_members`. A missing or forged value raises
`LotRequiredError` (contract since `0032`). Queued offline writes pass the
captured lot through `resolve_lot()`, which applies the same rule (`0182`): a
member, or a platform admin on an existing lot.
A direct insert that names no lot (`categories`, `tariffs`, `monthly_passes`,
`parking_settings`) takes it from the header through the column default
`client_lot_id()` (`0188`); the write policy then checks it. For any other writer
(seed, cron, service role, `security definer`) the default is still lot 1, so
those must always name the lot.

A lot admin registers a new vehicle with a direct insert: `registered_lot_id`
records the lot, which then reads the row (`0189`). A plate that already exists
is refused and never enters the scope of the lot that typed it. Three places
hold the scope rule and must change together: `vehicle_in_current_lot`,
`search_vehicles` and `update_vehicle_details`.

`monthly_passes.renewed_from_id` must be a pass of the same lot (`0190`,
trigger); another lot's pass and an unknown id both raise `PassNotFoundError`.

Cron jobs (`notify_overstays`, renewals, purges) deliberately avoid
`current_lot_id()` and act per row/site instead.

## 5. Migration rules

1. Add a new file `supabase/migrations/NNNN_name.sql`; never edit an applied one
   (the runner records the filename in `schema_migrations`).
2. New table → `enable row level security`, `grant select` (and the minimum
   needed) **and** policies in the same file.
3. Writes that need trust (money, capacity, users) go through
   `security definer` RPCs; plain table writes stay admin-only.
4. Grant `execute` explicitly; PostgREST does not expose functions otherwise.
5. Add a regression to `supabase/tests/rpc_test.sql`, or to a new
   `supabase/tests/*_test.sql` with its own transaction and fixtures (Success /
   Failure / Security). An upgrade over existing data goes in
   `billing_upgrade.sh`; two-connection races go in `billing_races.sh`, which
   stays last because it commits its fixtures. `supabase/tests/run.sh` runs
   them all. Every file must pass at any hour: a rolled back file still
   consumes ids (no literal user ids), a charge at `now()` must not depend on the
   night tariff, and two events of the same day need fixed hours of a past date.

## 6. Useful queries

```sql
-- occupancy of the active site
select * from public.occupancy_snapshot();

-- open sessions with plate and entry time
select s.id, v.plate, s.entry_time, s.lot_id
  from public.parking_sessions s
  join public.vehicles v on v.id = s.vehicle_id
 where s.status = 'open'
 order by s.entry_time;

-- revenue per site for today (as platform admin)
select l.name, coalesce(sum(s.amount_charged), 0) as total
  from public.parking_lots l
  left join public.parking_sessions s
    on s.lot_id = l.id and s.status = 'closed'
   and (s.exit_time at time zone 'America/Bogota')::date = current_date
 group by l.name
 order by total desc;

-- what the cron keeps
select public.expire_reservations(24);
select public.purge_stale_notifications(90);
select public.purge_expired_idempotency();
```

## 7. Billing, shift and evidence rules (`0072`/`0073`)

**Fare.** `fare_breakdown` bills `ceil(stay_seconds / 3600)` hours once for the
whole stay. The stay is split into two buckets per calendar day (day / night
window, lot business timezone) and the hours are distributed by largest
remainder of each bucket's seconds (`allocate_billable_hours`; ties go to the
earliest bucket). Each day is charged `day_hours × hourly + night_hours ×
nightly`, capped by the daily tariff. Only tariffs with `t.lot_id` equal to the
category's lot are read. Output keys are unchanged. Since `0205` the borders of the
buckets are instants, so a night with a clock change has its real length and a stay
is never billed 0 hours because the local time went back. Of several active tariffs of
one category and type, the one with the lowest id is charged.

**Category of a stay.** `parking_sessions.category_id` decides the tariff, the
capacity count and the report line of a stay. `vehicles` is shared by every
lot, so its category must never be read for a session: `check_in` (default for
the entry), `set_session_category` and `vehicle_history` (the vehicle's own
header) are the only readers left. An insert without a category gets the
vehicle's through `category_in_lot`. `update_vehicle_details` moves an open
session only when the new category belongs to the session's lot; closed
sessions are never rewritten. A category used by a session cannot be deleted.
The `0178` backfill keeps an open stay on the vehicle's old category when the
lot's own one has no active hourly tariff and the old one does. A stay whose
category has no active hourly tariff raises `MissingHourlyTariffError`: a lot
admin adds the tariff to that category, or saves the vehicle with a category of
the lot that has one, and the operator charges it again.

**Monthly pass.** A stay is free only with an active pass of the **session's
lot** covering the lot's business date (`check_out`, `check_out_preview`,
`slot_board`, `open_sessions_view`).

**Lost ticket.** `gross = greatest(fare, lost_ticket_fee of the session lot |
active daily tariff | 0)`; the pass is ignored and `p_payment_method =
'monthly_pass'` raises `LostTicketPassMethodError` (the client lets the
operator pick cash/card/transfer and retries). `check_out_preview` returns:

```json
{
  "session_id": 1, "amount": 6000, "has_pass": false,
  "entry_time": "…", "previewed_at": "…",
  "hourly_rate": 3000, "nightly_rate": null, "daily_rate": null,
  "day_hours": 2, "night_hours": 0, "days": 1,
  "daily_cap_applied": false, "elapsed_seconds": 5400,
  "lost_ticket_amount": 9000, "lost_ticket_due": 9000
}
```

`lost_ticket_due` is what the desk collects for a lost ticket after the online
payment (0 inside the grace window), by the rule `check_out` applies; the app
derives it when an older server does not send it.

**Free exits (`0192`).** `exempt`, and `monthly_pass` when no pass covers the
exit date, need `is_lot_admin(lot)`. The check runs after the key is claimed
(stored answers keep replaying) and after the settlement, so a valid pass or a
stay fully paid online closes for anyone. It raises `AdminRequiredError`, which
older apps translate, with the hint `ExitMethodAdminError`, which newer apps
read first. A 100 % validation, a reward or a zero fare keep the method sent
(`cash`) and are not affected.

**Back-dated exits (`0193`).** When a caller who is not an admin of the lot
closes a stay with `closed_recorded_at - exit_time` over 15 minutes, `check_out`
calls `notify_backdated_exit` (internal). It keeps one `exit_backdated` row per
admin, operator and business day of the recording: `data.exits` holds every exit,
and a new one makes the row unread, unpushed and first again. It never raises: a
failure is a database warning and the exit goes on.

**Free exits by validation (`0194`).** When a caller who is not an admin of the
lot closes a stay with `amount_charged = 0` and `applied` desk validations they
created took something off, `check_out` calls `notify_free_validated_exit`
(internal): one `exit_free_validation` row per admin, operator and business day,
with the same grouping as the back-dated one. Both go through
`notify_exit_group`; a new kind of grouped exit notice needs a text function and
a branch in `exit_group_notice`.

**Entry time.** `p_client_entry_time` must not be later than now + 5 min nor
older than `max_client_entry_age()` (7 days, `0180`), else
`InvalidEntryTimeError`. The limit only stops broken clocks (1970) and is
generous on purpose: an offline check-in that waited days in the outbox is a
real stay. Change it only in that function.

**Exit time.** `p_client_exit_time` must be within 12 h of the server clock
(`StaleExitTimeError`) and not later than now + 5 min nor before entry
(`InvalidExitTimeError`). `closed_recorded_at` stores the server time.

**Online payments.** `online_settlement_amounts(gross, paid, paid_at, exit,
grace)`: inside the window (`exit <= paid_at + grace`) the charge is exactly
`paid` and the desk due is 0; outside it the charge is `greatest(gross, paid)`
and the desk collects `charge - paid`. `check_out` stores
`amount_charged = online_paid_amount + desk_due` and sets `payment_method =
'online'` when nothing is left to collect (the caller can never send
`online`). A manual discount above the desk due raises `InvalidDiscountError`,
so inside the window a prepaid session takes none. `shift_totals` nets the
online part out of the desk methods and adds `online_sales`; `expected_cash` never includes it. `report_online_payments`
(lot admin) lists approved/voided intents of a business-date window.

**Pass renewal.** An offer freezes the next period (`end + 1` through the
month-aware end) and amount. `settle_pass_renewal` creates the child **after**
the approval; when the expiry job renewed first, it marks that pending charge
paid instead of creating a second pass, and a second approval of the same
offer is `late_closed` plus an admin review. The new period starts at
`greatest(offer.start, lot today)`: a late payment is not retroactive.
Reminders are deduped by `(offer|pass, cadence window)` through
`whatsapp_messages.dedupe_key`; the URL button parameter is the offer token.

**Dynamic pricing.** The lock is a versioned JSON snapshot written once at
insert (rule effect + floor/ceiling/round + occupancy); `fare_pricing_step`
never reads rules or settings again, so previews, check-out and reprints agree.
Base = tariff → pricing → merchant lines → reward → manual discount. A
pass holder or lost ticket is excluded. Offline entries may only keep a cheaper
lock; a public hold's promise wins when it is cheaper.

**Electronic invoicing.** Issuance is separate from `check_out`: the page, the
pass dialog or the cron sweeper call `issue_fiscal_document` after the money is
settled. The document total is the amount charged, `gross = total + discount`,
and `tax_base = round(total * 10000 / (10000 + tax_rate_bps))` (tax-inclusive
prices; one rule per lot). `next_fiscal_number` locks the active resolution
`for update`, so a rollback releases the number and the sequence stays gap-free.
Documents are immutable once numbered (only the delivery state and, while
`rejected`/`failed`, the customer data can change); an accepted credit note
stamps `voided_at` on the original, which frees the source for a new document.

**Loyalty rewards.** The closed-session trigger takes a per-plate advisory lock,
upserts the account, consumes any `reward` line of `fare_adjustments`, and then
applies the first failing rule as the skip reason (`reward_redeemed`, `pass`,
`lost_ticket`, `exempt`, `below_amount`, `below_minutes`, `same_day`). A counted
visit raises the counter; at N it creates the reward with the settings
snapshot, points the visit at it and resets progress. `fare_reward_step` only
reads (the preview has no side effect); it picks the oldest available
non-expired reward, honours the mode/choice, the merchant-stack switch and the
online-paid cap, and returns the adjustment line plus the info block. Reversal
never creates a reward: an available reward goes `reversed`, a redeemed one is
kept (no clawback of a benefit already given), and the progress returns to
`N-1` only when the earning reward was still available.

**Merchant agreements.** Benefits apply at check-out, never while the session
is open. `fare_quote` walks the `pending` validations ordered by
`(created_at, id)`: `percentage` rounds half up, `fixed_amount` is fixed,
`free_minutes` shortens the stay and re-bills it (lumpy because billing rounds
up hours), each line capped by the running amount, `max_amount` and what the
customer has not paid online yet (`0179`). The terms
are snapshotted at validation time. `check_out` stores `gross_amount` (after
pricing, before benefits) and `fare_adjustments`, marks the lines it used
`applied` and the rest `forfeited`. A pass holder, a lost ticket and a zero
benefit forfeit instead of charging. The token is 192 bits and hashed with
SHA-256 (tokens are high entropy); the PIN is server-generated and bcrypt
hashed; a wrong PIN is a JSON answer so the attempt counter commits.
`revoke_merchant_validation` takes the session lock (`for share`) before
reading the status, so it waits for a check-out and refuses what it applied.

**Shifts.** Sales, cash movements and cash pass payments attach only to the
actor's open shift (`closed_at is null`), locked `FOR SHARE`; `close_shift`
locks it `FOR UPDATE`, so its totals include every committed writer. A
check-out replayed after its shift closed goes to the actor's current open
shift, or to no shift. `shift_totals` allows the shift owner or an admin of the
shift's lot (`is_lot_admin`).

**Capacity locks.** `check_in`, `enforce_category_capacity` and
`create_reservation` take `group:<lot>:<category_group(name)>` before
`category:<id>`. Holds count until `reserved_until + reservation_grace(lot)`
for walk-ins, new holds, the occupancy that price rules read and every screen
with free places (`capacity_snapshot`, `occupancy_snapshot`, `slot_board`,
`public_availability`). `reservations_expiring` counts only holds before
`reserved_until`.

**Pass renewal.** `renew_monthly_passes` renews active auto-renew passes whose
`end_date` is before the lot's local today and deactivates only those. A
calendar-month period (`start + n months - 1 day = end`) renews as
`end + 1 … end + 1 + n months - 1 day`; any other period keeps its day count.
The amount is copied.

**Evidence.** Every `p_photos[].path` / `p_videos[].path` given to `check_in`
must be an object in the `evidence` bucket with `owner = auth.uid()` and must
not back another `evidence_photos` row (`EvidenceNotFoundError`,
`EvidenceAlreadyUsedError`). Deterministic names
`<clientRef>/<i><ext>` and `<clientRef>/video<ext>` satisfy the bucket policy.
Upload the files **before** calling (or replaying) `check_in`.

**Currency in notifications.** `format_money(amount, currency)` mirrors
`Money.format`: COP `$5.000` (no decimals), USD `US$1,234.50` (minor units
/ 100), BRL `R$ 1.234,56`, negative `-$1.000`.

**Country and currency (`0161`/`0162`).** `parking_settings.country` (`CO`
default, `US`, `BR`) is independent of `currency` (`COP`, `USD`, `BRL`); the
app proposes the country's currency. Trigger `trg_parking_settings_region`:
unknown codes -> `InvalidCountryError`/`InvalidCurrencyError`; a currency
change on a lot with monetary history (`lot_money_history`: charged sessions,
shifts, passes, tariffs, pricing rules, merchants, loyalty rewards) ->
`CurrencyLockedError` (an empty lot may change it; `lost_ticket_fee` and
`online_payment_min_amount` reset); online payments need `CO` + `COP`
(`OnlinePaymentsUnavailableError`) and so does electronic invoicing
(`FiscalUnavailableError`, also from `trg_fiscal_settings_region`); a country
change moves `business_timezone` only while it is the old country's default.
`lot_region_status()` (lot admins) returns country, currency, lock and its
reasons, and whether invoicing is on. Public booking/waitlist phones follow
`phone_local_for_country` (CO `3XXXXXXXXX`, US NANP, BR `DDD9XXXXXXXX`; stored
national, checks relaxed to 10-11 digits); `public_availability` exposes
`lot.country`; pass renewal WhatsApp numbers use `lot_phone_e164`.

**LPR gate (`0131`-`0134`).** `lpr_settings` (one row per lot; mode, thresholds,
default category, system operator) with a member read policy and the audit
trigger, written only by `set_lpr_settings`; `lpr_camera_config` (one direction
per camera, read through `get_lpr_settings`); `lpr_events` and `lpr_reads`
(no client grants: reads go through `list_lpr_events`). The device RPCs
(`device_lpr_config`, `device_ingest_lpr_read`,
`device_lpr_attach_snapshot`) are service-role only; the operator RPCs are
`list_lpr_events`, `confirm_lpr_entry` (runs `check_in` as the caller, with
`p_idempotency_key = 'lpr-confirm:<event>'`), `dismiss_lpr_event` and, for the
jobs, `expire_lpr_events` / `purge_lpr_events` (`expired_lpr_snapshots`, `0203`, lists its
photos without deleting). Auto entry impersonates the
lot's system operator by setting the request claims inside the ingest
transaction and restoring them afterwards. `can_read_lpr_snapshot(path)` backs
the Storage read policy for snapshots that are not yet evidence.

**Barrier control (`0135` so far).** `barrier_config` stores one row per
`barrier` device (direction, paired camera, the event rules and the timings the
firmware enforces); a check trigger refuses a device that is not a barrier and a
camera from another lot. Members read through `list_barriers()`, admins write
through `set_barrier_config()` (a zero camera id clears the pairing).
`device_firmware` (shared with the sensor wave) and the private `firmware`
bucket hold signed releases; the bucket has no client policy. `barrier_commands`
is the queue and the audit trail (source, nonce, status, deliveries, short
TTL); `barrier_events` stores the device-reported events (unique per device and
`client_ref`). The service-role RPCs deliver, acknowledge and record events;
`expire_barrier_commands` and `purge_barrier_events(365)` run from the jobs.
`barrier_issue_command` is the only issuer (check-in, paid exit, recognised
pass, manual, online-payment hook); it de-duplicates an open command and
records an `expired` one (with a notification) when the device is offline. Since
`0203` it expires overdue commands first and stores an `issued_at` at least one
second after the last one; the triggers open once per LPR event and skip late data
(`docs/barrier-control.md`). The
three triggers are wrapped so they never roll back check-in/check-out.
`request_manual_barrier_open` requires a reason, an online and idle barrier and
allows ten opens per user per hour. Its optional `p_idempotency_key` (`0177`)
makes a retry answer with the first command and its **current** status
(`{command_id, expires_at, status, replayed}`) without a new command,
notification or use of the hourly limit; refused calls store nothing. It first
calls `expire_device_barrier_commands` (internal), so an overdue command the job
has not swept yet reads `expired` and does not block the next opening.
Manual requests are serialized per barrier by an advisory lock
(`barrier_manual_open`, device); automatic openings do not take it.
`list_barriers` exposes the config and the
in-flight command; `release_device_firmware` is platform-admin only.

**Branding writes without the lot header (`0164`).** Storage does not forward
`x-lot-id`, so `is_admin()` is false for a lot admin there. `can_manage_branding(name)`
decides from `lot_members` and the object name (`logo_<id>`, `cover_<id>`):
a lot admin writes its own logo/cover, a platform admin writes any; reads are
unchanged.

**Currency change resets money thresholds (`0167`).** Besides
`parking_settings.lost_ticket_fee`/`online_payment_min_amount` (`0161`), an
`after update of currency` trigger rewrites `anomaly_settings.shortage_min_amount`
and `adjustment_min_amount` with the default of the new unit (COP 5000/1000,
BRL 2500/500, USD 500/100), creating the row when the lot had none.

**Initial lot membership (`0163`).** `handle_auth_user` passes
`app_metadata.initial_lot_id` (service role only) to the profile trigger, so a
user created for lot N never joins lot 1, not even briefly; without the field
the old default applies.

**Bay sensors (`0139`-`0141`).** `bay_sensors` maps one hub channel to one bay
(unique when mapped; the check trigger requires a same-lot `sensor_hub` and
bay), `bay_sensor_events` stores transitions, `bay_mismatches` keeps one open
row per bay and kind, and `bay_sensor_settings` holds the debounce/stale/flap/
grace/cooldown values (effective defaults per lot). `device_bay_report`
applies reports in order, deduplicates by `last_report_at` and records the
previous effective state; `bay_effective_state` and `bay_health` compute at
read time. `evaluate_bay_mismatches` (job, per-lot advisory lock) opens,
auto-resolves and cools down the three mismatch kinds and alerts the lot;
`bay_occupancy`, `list_bay_sensors`, `map/unmap_bay_sensor`,
`set_bay_sensor_threshold`, `dismiss_bay_mismatch` and the settings pair are
the client RPCs. Nothing here touches capacity or a session.

**WhatsApp dial code (`0168`).** `trg_whatsapp_messages_dial_code` (before
insert) stores `to_phone` as international digits using the lot's country;
numbers that are already international or foreign are kept.

**Low-rating alert (`0169`).** An insert in `session_feedback` with
`rating <= 3` creates a `feedback_low` notification for each active admin of
the lot (`lot_members.role = 'admin'`).

**Public price estimate (`0170`).**
`public_booking_estimate(p_lot_id, p_category_id, p_minutes)` (anon) returns
`{minutes, amount, currency}` for a stay starting now: `fare_breakdown` plus
the current dynamic-pricing lock. Null without an hourly tariff; raises
`InvalidDurationError` (outside 1..1440), `LotNotFoundError` or
`CategoryNotFoundError`.

**Business time zone (`0171`).** `trg_parking_settings_timezone` accepts only
IANA region names or `UTC` (`InvalidTimezoneError`).

**Account creation (`0172`).** `handle_auth_user` finishes the account on the
metadata update GoTrue sends after the insert: platform ownership of the first
admin, initial lot and lot role. Memberships that the old path left in lot 1
are not removed automatically, because a deliberate one looks the same. Review
them with:

```sql
select u.username, lm.role, a.raw_app_meta_data ->> 'initial_lot_id' as created_for
  from public.lot_members lm
  join public.users u on u.id = lm.user_id
  join auth.users a on a.id = u.auth_user_id
 where lm.lot_id = 1
   and lm.created_at = u.created_at
   and coalesce(a.raw_app_meta_data ->> 'initial_lot_id', '1') <> '1';
```

**Push queue (`0201`).** `take_push_batch(p_fcm, p_web, p_limit)` (service role)
gives `push-dispatch` the oldest pending notices that a configured channel can
deliver. A device receives the notices created since it belongs to its user
(`created_at`, renewed when a token or a browser changes hands), so registering
one later sends nothing old. The rest is closed with `pushed_at` and no failed
attempt, 1000 per run, and stays unread in the app. After three failed attempts
`pushed_at` stays empty: `push_attempts >= 3 and pushed_at is null` counts the
notices that could not be delivered. There is no age limit for a late push.

**Error reports (`0201`).** `report_client_error` (signed-in users only) keeps
one row per user, platform, version, message and stack in 24 hours and counts the
repeats. Limits per 24 hours: 30 rows per user and 500 in total, where a user
without reports still gets one. Over the limit it answers `stored: false`. Sizes:
message 2000, stack 8000, context 4000 bytes (then its first 1000 characters).

**Last admin (`0154`, `0195`, `0202`).** A lot never loses its last active
admin: `set_lot_member` and `admin_update_user` (service role, used by
`admin-users` to change the role, the access or the lot of a user, and before
deleting one) raise `LastAdminError`. Both lock the admin rows of the lot. The
way out: a platform admin gives the lot another admin in Sites, then repeats the
change. `admin-users` stores the change before it asks GoTrue; if GoTrue refuses
(4xx) it puts it back, and without a clear answer the change stays.
