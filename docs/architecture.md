# Architecture

Hexagonal (Ports & Adapters) + Clean Architecture on the client, and a
database-centric backend: **there is no application server**. PostgreSQL owns
the business rules (SQL RPCs), and PostgREST/GoTrue/Storage/Realtime expose it
to the Flutter app under Row Level Security.

## 1. System context

```mermaid
flowchart LR
  subgraph people
    operator[Operator<br/>check-in / check-out / cash]
    admin[Admin<br/>reports / users / settings]
  end

  app["Flutter app<br/>(Android + Web)"]

  subgraph supabase["Self-hosted Supabase (Docker)"]
    gw[Envoy gateway]
    auth[GoTrue<br/>PIN → JWT]
    rest[PostgREST<br/>tables + RPCs]
    storage[Storage<br/>evidence / branding]
    rt[Realtime<br/>notifications]
    fn["Edge Functions<br/>admin-users / push-dispatch"]
    db[("PostgreSQL 17<br/>schema + RLS + RPCs")]
  end

  fcm[[Firebase Cloud Messaging]]
  push[[Web Push / VAPID]]

  operator --> app
  admin --> app
  app -->|HTTPS + JWT| gw
  gw --> auth & rest & storage & rt & fn
  auth & rest & storage & rt & fn --> db
  fn -.->|background push| fcm & push
```

| Layer | Responsibility |
|---|---|
| Flutter app | UI, state (Cubits), offline cache and outbox. Talks only to the gateway. |
| Envoy | Single entry point: routes `/auth/v1`, `/rest/v1`, `/storage/v1`, `/realtime/v1` and `/functions/v1`; Studio stays loopback-only on `:3000`. |
| GoTrue | Authentication. Usernames map to `<user>@parking.local`, the PIN is the password. |
| PostgREST | REST over tables (RLS-scoped) and `rpc/*` (business operations). |
| Storage | Private `evidence` bucket, public `branding` bucket. |
| Realtime | Streams `public.notifications` rows to the signed-in user. |
| Edge Functions | `admin-users` (GoTrue admin API with the service key) and `push-dispatch` (FCM + Web Push). |
| PostgreSQL | Tables, constraints, RLS policies, `security definer` RPCs, triggers (capacity, notifications, auth mirror). |

## 2. Flutter architecture (by feature)

```mermaid
flowchart TB
  subgraph presentation
    pages[pages + widgets<br/>context.l10n, no business rules]
  end
  subgraph application
    cubits[Cubits + use cases<br/>ResilientCubit, Submission]
  end
  subgraph domain
    entities[entities + repository ports<br/>depends on nothing]
  end
  subgraph infrastructure
    adapters[Supabase adapters<br/>Hive caches, DTOs, outbox]
  end

  pages --> cubits --> entities
  cubits --> entities
  adapters -.implements.-> entities
  pages -->|reads state| cubits
```

```
lib/
├── app/                 # composition root: get_it modules, router, shell
│   ├── di/              #   one module per feature + injection.dart
│   ├── router/          #   go_router config, route access policy
│   └── shell/           #   bottom bar / collapsible sidebar, offline banner
├── core/                # cross-cutting: error/failure, sync outbox,
│                        #   l10n, theme, widgets, lot context, receipts
└── features/<feature>/
    ├── domain/          #   entities + repository ports (+ commands)
    ├── application/     #   cubits and use cases
    ├── infrastructure/  #   Supabase + Hive adapters, DTOs/mappers
    └── presentation/    #   pages and widgets
```

Rules enforced by review and tests:

- `domain/` imports nothing from Flutter or Supabase.
- Cubits extend `ResilientCubit` so a future resolving after `close()` cannot
  throw; action outcomes are modelled as `Submission`.
- Every user-facing string comes from `context.l10n` (es/en, 390 keys at
  parity); printed receipts use `ReceiptLabels`.
- Repositories hide the network/cache split: `load()` = remote → cache, with
  `NetworkFailure` falling back to the cache.

## 3. Login and session

```mermaid
sequenceDiagram
  participant U as Operator
  participant A as App (AuthCubit)
  participant G as GoTrue
  participant DB as PostgreSQL
  participant L as LotsCubit

  U->>A: username + 6-digit PIN
  A->>G: POST /auth/v1/token (email = user@parking.local)
  G->>DB: verify password hash
  DB-->>G: ok
  G-->>A: access_token (JWT) + refresh_token
  A->>A: store JWT (secure storage) + profile (Hive)
  A->>L: load memberships (my_lots)
  L->>L: restore persisted lot, apply x-lot-id header
  A->>A: flush outbox, start push, reload branding
```

- The JWT lives in `flutter_secure_storage`; Hive only keeps the profile.
- GoTrue rotates tokens; the auth-state listener rewrites the Hive snapshot.
- Logout clears reference-data caches and signs out locally; the outbox is
  **never** cleared (work done offline must still reach the server).
- The home dashboard keeps its last successful KPIs (occupancy, today, trend
  and capacity) in the Hive `cache` box, keyed by site. When a load fails the
  cubit serves that snapshot with `cachedAt`, the UI marks it as offline data
  and hides the live board/inside list; the next complete load rewrites it.
  A degraded load (one KPI failed) never overwrites a complete snapshot.

## 4. Check-in (online and offline)

```mermaid
sequenceDiagram
  participant U as Operator
  participant P as CheckInPage/Cubit
  participant R as CheckInRepository
  participant S as Storage
  participant F as rpc/check_in
  participant DB as PostgreSQL
  participant O as Outbox

  U->>P: plate + evidence photos
  P->>R: createCheckIn(...)
  R->>R: client_ref = new UUID, entry time captured now
  R->>S: upload photos (path = <client_ref>/<file>)
  R->>F: check_in(plate, photos, Idempotency-Key=client_ref)
  F->>DB: capacity (lot, category) + reservation + blacklist checks
  DB-->>F: session row
  F->>DB: trigger → admin notifications
  F-->>R: 201 session (id, lot_id, ticket)
  R-->>P: ParkingSession

  Note over R,O: On NetworkFailure instead
  R->>O: enqueue {client_ref, client_entry_time, lot_id, photos}
  R-->>P: optimistic session (status pendingSync)

  Note over O,DB: SyncService drains the queue when online
  O->>F: check_in(..., Idempotency-Key=same client_ref, p_lot_id=captured)
  F-->>O: original session (replay) or new one
```

Key invariants:

- `client_ref` is generated **before** the first attempt and reused for every
  replay, so a lost response never creates a duplicate or a dead letter.
- The entry time is captured on the device (validated server-side with a 5
  minute skew tolerance), so billing starts when the operator acted.
- The lot is captured at enqueue time and validated by `resolve_lot()`, so a
  queued entry lands in the site where it happened even after a lot switch.

### Outbox states

```mermaid
stateDiagram-v2
  [*] --> Pending: mutation queued (payload + baseVersion + base snapshot)
  Pending --> [*]: replayed (settled)
  Pending --> Pending: ServerFailure / backoff, or auto-merge rebased
  Pending --> DeadLetter: ValidationFailure (never retried)
  Pending --> Conflict: VersionConflictFailure (needs a human)
  Conflict --> Pending: keep mine / merge fields / keep delete (rebased)
  Conflict --> [*]: keep theirs / accept deletion (adopt server row)
  DeadLetter --> [*]: discarded by the operator
```

`version` columns (`vehicles`, `tariffs`, `categories`, `parking_settings`)
plus the `x-versioned-write` header make a stale write a conflict instead of a
silent overwrite. The outbox entry keeps the version and the cached row it was
based on, so `SyncService` can three-way merge disjoint field edits without
asking; only overlapping fields reach the operator, who chooses per field in
the conflict dialog. Conflicts are parked (`needsResolution`) and never
replayed until resolved. Check-in/check-out are safe by idempotency instead of
by version.

## 5. Check-out and billing

```mermaid
sequenceDiagram
  participant U as Operator
  participant P as CheckOutPage/FlowCubit
  participant F as rpc/check_out
  participant DB as PostgreSQL

  U->>P: choose payment method (+ discount, lost ticket)
  P->>F: check_out(session, method, discount?, lost_ticket?)
  F->>DB: validate session/lot, payment method, discount guard
  F->>DB: calculate_fare(category, entry, exit, has_pass)
  alt lost ticket
    F->>DB: ignore pass, charge full daily tariff + reason
  end
  F->>DB: attach open shift of (operator, lot), write amount/ticket
  F->>DB: trigger → check-out notification
  F-->>P: receipt (amount, method, ticket, discount)
```

Billing rules live in `calculate_fare()`: fractional hours ceil per day,
daily cap per day touched, night window replaces the day tariff, monthly pass
→ 0. Discounts are admin-only with a required reason and an audit trail; lost
tickets require a reason and charge the full daily tariff. Ticket numbers carry
the site code (`TCK-<LOT>-000123`).

## 5b. Online payment (Wompi)

```mermaid
sequenceDiagram
  participant C as Customer (/evidence)
  participant FN as payment-intent
  participant DB as PostgreSQL
  participant W as Wompi
  participant WH as payment-webhook
  participant J as payments-reconcile
  participant O as Operator

  C->>FN: session + plate
  FN->>DB: create_session_payment_intent
  DB->>DB: session_settlement → fare_quote + grace rule
  DB-->>FN: reference, frozen amount
  FN-->>C: checkout_url (signed)
  C->>W: pay (card/PSE/Nequi)
  W->>WH: transaction.updated (+ checksum)
  WH->>WH: verify SHA-256 checksum, age and signed list
  opt late event or another signed list
    WH->>W: GET /transactions/{id} (private key)
    W-->>WH: the transaction as Wompi has it
  end
  WH->>DB: apply_payment_event (idempotent event row)
  DB->>DB: settle_payment_intent → online_paid_amount/paid_at
  DB-->>O: "online_payment" notification
  W-->>C: redirect /evidence?session&pay=reference
  C->>DB: payment_intent_status(reference, plate) every 3 s
  O->>DB: check_out → online_settlement_amounts → desk_due
  Note over J,DB: a lost webhook is recovered by the reconcile job<br/>through the same apply_payment_event path
```

The browser never holds a gateway key: `payment-intent` and the webhook use
the service role, the amount is computed server-side and frozen in
`payment_intents`, and `payment_events` (unique per gateway transaction and
status) makes a replayed event a no-op. Inside the grace window the session
charges exactly what was paid; after it the desk collects the difference.
`online` is written only by the database, never by the client.

A valid checksum is not enough to trust an event: Wompi joins the signed values
without a separator and the unsigned body says which ones they are, so the same
characters can be read as other values. `payment-webhook` applies an event
directly only when it is at most 10 minutes old, signs exactly
`transaction.id`, `transaction.status`, `transaction.amount_in_cents` in that
order, and has strict types, which leaves one possible reading. Any other signed
event up to 48 hours old is a hint: the transaction is read from Wompi by id and
applied only if id, reference, amount and currency match. No match answers 200
(`not_confirmed` in the log); no answer from Wompi is a 500, so it retries.
The reference and the currency are not in the signed list, so on the direct path
they rely on the event reaching only Wompi and this server.

The grace window starts at `payment_intents.paid_at` (when the customer paid, by
Wompi's clock); `approved_at` is when it was credited, and the reports use it.

## 5c. Electronic invoicing (outbox)

```mermaid
sequenceDiagram
  participant O as Operator
  participant APP as Flutter
  participant DB as PostgreSQL
  participant J as jobs (cron)
  participant FN as fiscal-dispatch
  participant P as Proveedor tecnologico

  O->>APP: check-out (unchanged) + optional invoice data
  APP->>DB: issue_fiscal_document(source, customer?)
  DB->>DB: next_fiscal_number (row lock) + fiscal_amounts
  DB-->>APP: number + status pending
  APP-->>O: receipt "documento electronico en proceso"
  J->>DB: enqueue_pending_fiscal_documents (always mode, POS after 10 min)
  J->>FN: POST /functions/v1/fiscal-dispatch (service key)
  FN->>DB: claim_fiscal_documents (FOR UPDATE SKIP LOCKED)
  FN->>P: submit(payload, Idempotency-Key) / query(provider id)
  P-->>FN: accepted | rejected | processing | transient
  FN->>DB: record_fiscal_result (accepted: CUFE + QR, credit note voids original)
  O->>APP: history reprint
  APP->>DB: fiscal_document_for_session
  DB-->>APP: number, CUFE, QR (no customer PII)
```

If the invoice is not issued, the app keeps the typed customer with
`request_fiscal_invoice`; without an answer, or when the check-out itself is
queued, the request waits in the encrypted outbox as its own entry
(`fiscalRequest`). The server accepts it before or after the check-out. The
sweeper then issues the invoice with it, never a POS document; a request that
arrives after the POS document changes nothing and notifies an admin. A database
without `0186` keeps nothing online, and queued requests wait for the upgrade.

`mode = 'off'` (default) creates nothing; without `FISCAL_PROVIDER_*` the
function answers `{configured:false}` and documents stay `pending`. Every DIAN
rule (document type, IVA rate, codes, resolution fields, CUFE/CUDE, QR) is an
ASSUMPTION pending the owner's and accountant's confirmation.

## 5d. Report assistant

```mermaid
sequenceDiagram
  participant A as Admin (/report-assistant)
  participant APP as Flutter
  participant FN as report-assistant
  participant DB as PostgreSQL (PostgREST)
  participant M as DeepSeek API

  A->>APP: question (es/en)
  APP->>FN: POST ask (Authorization + x-lot-id, SSE)
  FN->>DB: ai_budget_reserve (caller JWT) → 429 if over budget
  loop bounded tool loop
    FN->>M: chat/completions (tools, system prompt, redacted question)
    M-->>FN: tool calls (report RPC + args) / submit_answer
    FN->>DB: GET rpc/report_* with the caller's JWT and x-lot-id
    DB-->>FN: projected aggregate JSON (plates/owners/notes removed)
  end
  FN->>FN: resolve figures (call id + path) with integer math
  FN-->>APP: SSE started/tool/answer/done
  APP->>APP: re-verify each figure from its raw sources
  FN->>DB: ai_usage_close (service role, no content)
```

The service key is used for one call, closing the function's own reservation
(`_shared/ai/usage.ts`), so an expired session does not leave it open; tools execute under the caller's
identity, so a prompt injection cannot reach another lot or a write. Without
`DEEPSEEK_API_KEY` the function answers `{configured:false}` and reserves
nothing. Every DIAN-style provider decision is out of scope here; the AI
provider sees only aggregated, field-allowlisted report data.

## 5e. Damage comparison (advisory)

```mermaid
sequenceDiagram
  participant O as Operator
  participant APP as Flutter
  participant DB as PostgreSQL
  participant FN as damage-compare
  participant S as Storage
  participant M as DeepSeek vision

  O->>APP: check-out + optional exit photos
  APP->>S: upload exit-<session>-<clientRef>/<i>.jpg
  APP->>DB: add_exit_evidence(session, paths) (phase=exit, max 5)
  APP->>DB: begin_damage_comparison(session) (caller JWT)
  APP->>FN: run session (Authorization, x-lot-id)
  FN->>DB: ai_budget_reserve('damage_compare')
  FN->>S: render entry/exit photos at 1024 px (caller JWT)
  FN->>M: chat/completions with image_url parts, JSON answer
  M-->>FN: findings (zones, classification, confidence)
  FN->>FN: normalise + downgrade unsupported "new" + overall verdict
  FN->>DB: store_damage_comparison (service role only)
  APP->>DB: get_damage_comparison
  O->>APP: confirm/dismiss with a note (audited)
```

The model never writes a verdict: the code downgrades "new" to "uncertain"
unless a clear entry/exit pair, medium/high confidence and a same-vehicle yes
support it, and computes the overall result. Exit photos need connectivity in
v1; billing and the check-out path never change.

## 5f. Device gateway

```mermaid
sequenceDiagram
  participant D as Device (camera/barrier/hub)
  participant G as device-gateway
  participant DB as PostgreSQL

  D->>G: GET /v1/time
  G-->>D: server_time, max_skew 300 s
  D->>G: POST /v1/heartbeat<br/>X-Device-Key, X-Device-Seq, X-Device-Timestamp
  G->>DB: device_lookup(prefix) (service role)
  DB-->>G: id + key_hash
  G->>G: SHA-256(key) constant-time compare
  G->>DB: device_accept_request(id, seq, sent_at, firmware)
  DB-->>G: ok | disabled | skew | replay | rate
  G->>DB: device_heartbeat(id, status)
  G-->>D: server_time, heartbeat_interval_s, device, offline_minutes
  Note over DB: offline_notified_at + notify_offline_devices()<br/>alerts the lot admins once per silence
```

The device never sends a lot id or a user JWT: the gateway derives both from
the registry. The service key lives only in this function; the follow-up
hardware changes add routes to the same table and reuse the same checks.

## 5g. LPR gate (plate camera)

A fixed camera runs a small edge service (Jetson/CPU reference in `edge/lpr/`,
task 7 of the change) that samples RTSP frames, reads plates and posts them to
the device gateway. The camera is just another device: same key, sequence and
clock rules as the heartbeat. The server owns the decision — voting, debounce
and the decision table — because the camera can lie or misread. Auto entries
impersonate the lot's system operator inside one transaction; exits only raise
an alert for the desk and never touch a session.

```mermaid
flowchart LR
  cam[Fixed camera] -->|RTSP| edge[Jetson edge service]
  edge -->|X-Device-Key + reads| gw[device-gateway /v1/lpr/*]
  gw -->|service role| db[(lpr_reads / lpr_events)]
  db -->|decide| ci[check_in as system operator]
  db -->|notifications| gate[/gate inbox/]
  gate -->|confirm / dismiss| db
  gate -->|unpaid exit| co[Check-out]
  db -->|snapshot| bucket[(evidence/lpr/...)]
```

The reference service now runs the full loop with a local vision model
(`lpr_edge/vlm.py`: detection and OCR over an OpenAI-compatible server) and a
still or RTSP source, and posts real reads to the gateway; the ONNX/TensorRT
engines remain the production path for frame rate, and the physical validation
is still pending. The protocol, the schema, the gateway routes and the UI are
covered by SQL, Deno, pytest and widget tests plus a live end-to-end smoke that
registers a camera, reads a plate and votes a pending event with its snapshot.

## 5h. Barrier control

The barrier is a device like the camera: it authenticates with its own key,
polls the gateway for commands and acknowledges them. The server decides to
open it (check-in, paid exit, recognised pass, manual request) and the
gateway signs the order with Ed25519; the firmware verifies the signature, the
device id, the TTL and the replay state before energising the relay. The
controller's safety devices keep the physical authority.

```mermaid
flowchart LR
  ev[Check-in / paid exit / pass / manual] --> db[(barrier_commands)]
  db -->|poll| gw[device-gateway /v1/barrier/*]
  gw -->|sign Ed25519| b[ESP32 barrier]
  b -->|ack + events| gw
  gw --> db
  ui[/barrier page/] -->|manual open + reason| db
  db -->|alerts| notif[Notifications]
```

## 5i. Bay sensors (physical occupancy)

A hub reports the physical state of the bays. Sensors are **advisory**: they
never change the capacity, never open or close a session and never block a
check-in. The server computes the effective state at read time and ranks the
sensor health; a job compares the physical state with the sessions and opens at
most one discrepancy per bay and kind, after a grace window and with a cooldown
after a dismissal. The app reads the layer with its own cubit (live-only, never
cached) and paints an advisory dot on the board plus a dismissible discrepancy
card. See [`bay-sensors.md`](bay-sensors.md).

```mermaid
flowchart LR
  hub[ESP32 sensor hub] -->|POST /v1/bays/report| gw[device-gateway]
  gw -->|service role| db[(bay_sensors / events / mismatches)]
  db -->|job| ev[evaluate_bay_mismatches]
  ev -->|alerts| notif[Notifications]
  db -->|bay_occupancy| app[Board dot + alerts card]
  app -->|dismiss| db
```

## 6. Shifts and cash

An operator opens one shift per site (`unique (operator_id, lot_id)`), records
withdrawals/deposits, and closes by counting the drawer. `shift_totals()`
recomputes expected cash from the sessions attached to that shift plus the
pass payments collected in cash, so it is always derived, never stored stale.
Closed shifts can be corrected by an admin with a mandatory reason; the
previous/new reconciliation stays in `shift_adjustments`.

## 7. Notifications

```mermaid
flowchart LR
  db[(notifications table)] -->|Realtime row| app[In-app bell + inbox]
  db -->|trigger: check-in/out, shift close| db
  cron[cron: passes, overstay, renewal] --> db
  fn[push-dispatch] -->|reads pending rows| db
  fn --> fcm[FCM]
  fn --> webpush[Web Push]
  fcm --> android[Android notification]
  webpush --> browser[Browser notification]
```

- In-app notifications need no configuration.
- Background delivery is opt-in: FCM service account for Android, VAPID keys
  for browsers. `push-dispatch` is service-role-only and also prunes dead
  endpoints. Notices of users without a device take no place in its queue.
- Tapping a notification deep-links by type (`/shift`, `/monthly-passes`,
  `/history?plate=…`).

## 8. Multiple parking sites

```mermaid
sequenceDiagram
  participant App
  participant L as LotContext
  participant GW as Envoy → PostgREST
  participant DB as PostgreSQL

  App->>L: login / user picks a site
  L->>L: persist lot id (Hive)
  L->>GW: header x-lot-id: 2 on every request (mandatory)
  GW->>DB: current_lot_id() validates membership
  alt member
    DB-->>App: lot 2 rows only
  else missing / forged / not a member
    DB-->>App: LotRequiredError
  end
```

Every site-owned table carries `lot_id`. RLS filters reads, and every
`security definer` RPC stamps/filters the active lot explicitly (definer
functions bypass RLS). `parking_settings`, branding and the logo are per lot;
capacity is per `(lot, category)`; reports default to the active lot and
platform admins can request the consolidated view.

## 9. Security model

| Control | Implementation |
|---|---|
| Authentication | GoTrue only; 6-digit PIN (min length 6), signup disabled, `/token` rate-limited by client header. |
| Authorization | `public.users.role` (platform admin/operator) + `lot_members.role` per site; `is_admin()` / `is_lot_admin()`. |
| Data isolation | RLS on every table (`lot_id = current_lot_id()` for site data, ownership for notifications/tokens). |
| Writes | Only through `security definer` RPCs that derive the actor from `auth.uid()` and enforce idempotency. |
| Storage | `evidence` private and readable only through a session of the active lot; `branding` public read, admin write. |
| Service key | Never in the client; only inside `admin-users` / `push-dispatch` (server-side env). |
| Auditing | Discounts (actor/reason/instant), shift corrections, pass payments; WhatsApp/contact data is branding-only. |

## 10. Deliberate trade-offs

| Decision | Why |
|---|---|
| No application server | One deployable, no duplicated business rules, RLS is the boundary. |
| SQL RPCs own logic | Billing/capacity must be atomic; the client cannot be trusted. |
| Hive + outbox instead of live-sync | A parking lot loses connectivity; operators must keep working. |
| Row `version` + field-level merge instead of last-write-wins | Two operators editing the same tariff/category/settings row must not silently overwrite each other; disjoint edits still merge without asking. |
| Header-selected lot (mandatory) | No re-login to switch sites; validated server-side, so it is only a selector. Missing header fails closed. |
| PDF/thermal receipts, no e-invoicing | Product scope: internal receipt only. |
| Separate `admin-users` function | GoTrue admin API needs the service key; it must never reach the app. |
