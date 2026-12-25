# Infrastructure

Everything runs with Docker Compose. `docker-compose.yml` (repo root) includes
`supabase/docker-compose.yml` (the Supabase stack) and adds the one-shot
`supabase-migrate` job.

## 1. Services

| Compose service | Image | Role | Exposed |
|---|---|---|---|
| `api-gw` | `envoyproxy/envoy:v1.39.1` | Single HTTP entry point; routes to the services below | `${API_GW_HTTP_PORT}` → `8000` |
| `studio` | `supabase/studio:2026.10.12` | Database UI | only through the gateway |
| `auth` | `supabase/gotrue:v2.197.0` | GoTrue: PIN login, JWT, users | internal `9999` |
| `rest` | `postgrest/postgrest:v14.18` | REST + `rpc/*` over the `public` schema | internal `3000` |
| `realtime` | `supabase/realtime:v2.143.3` | Postgres changes stream (notifications) | internal `4000` |
| `storage` | `supabase/storage-api:v1.81.0` | Object storage (evidence, branding) | internal `5000` |
| `imgproxy` | `darthsim/imgproxy:v3.31.4` | Image transforms for Storage | internal `5001` |
| `meta` | `supabase/postgres-meta:v0.100.0` | Schema introspection for Studio | internal `8080` |
| `functions` | `supabase/edge-runtime:v1.77.4` | `admin-users`, `push-dispatch`, `evidence-archive`, `whatsapp-dispatch` | internal `9000` |
| `db` | `supabase/postgres:17.6.1.136` | PostgreSQL 17 + roles/extensions | `${POSTGRES_PORT}` → `5432`, pooler `${POOLER_PROXY_PORT_TRANSACTION}` → `6543` |
| `supavisor` | `supabase/supavisor:2.9.13` | Connection pooler | `6543` (transaction mode) |
| `supabase-migrate` | `postgres:17-alpine` | Applies `supabase/migrations/*.sql` once | none (one-shot) |

```mermaid
flowchart LR
  client[Flutter app] -->|:8000| gw[api-gw / Envoy]
  gw -->|/auth/v1| auth
  gw -->|/rest/v1| rest
  gw -->|/storage/v1| storage
  gw -->|/realtime/v1| rt
  gw -->|/functions/v1| fn
  gw -->|/| studio
  auth & rest & rt & fn & studio --> db[(db)]
  rest -.-> meta
  storage --> imgproxy
  storage --> files[("volumes/storage")]
  db --> pgdata[("volumes/db/data")]
  pooler[supavisor :6543] --> db
```

## 2. Ports and exposure

Local development exposes the gateway (`8000`) and Postgres (`5432`/`6543`).
In production bind them to loopback so only the TLS proxy is public:

```ini
API_GW_HTTP_PORT=127.0.0.1:8000
POSTGRES_BIND_ADDRESS=127.0.0.1
POOLER_PROXY_PORT_TRANSACTION=127.0.0.1:6543
```

`POSTGRES_PORT` stays a plain number: the containers use it to reach the database,
so an address in it stops the whole stack. Docker publishes ports around `ufw`: a
firewall rule does not replace these lines.

## 3. Persistent data

| What | Where | Backup |
|---|---|---|
| Database | `supabase/volumes/db/data` (on the host) | `supabase/backup.sh` → `pg_dump` |
| Evidence + branding objects | `supabase/volumes/storage` | `supabase/backup.sh` → tar |
| Studio snippets | `supabase/volumes/snippets` | not critical |
| Edge Functions source | `supabase/volumes/functions` (in git) | git |
| Envoy config | `supabase/volumes/api/envoy` (in git) | git |

Losing that directory means losing the database. `docker compose down` keeps it,
and so does `down -v`, which deletes the `db-config` volume instead (the key of
`pgsodium`/Vault, not used by the app).

## 4. Configuration

`.env` (from `.env.example`, secrets filled by `supabase/generate-env.sh`):

| Group | Keys | Notes |
|---|---|---|
| Database | `POSTGRES_PASSWORD`, `POSTGRES_DB`, `POSTGRES_PORT` | The app DB is `parking` by default. |
| JWT | `JWT_SECRET`, `ANON_KEY`, `SERVICE_ROLE_KEY`, `JWT_EXPIRY` | Rotating invalidates all sessions. |
| Gateway | `API_GW_HTTP_PORT`, `SUPABASE_PUBLIC_URL`, `API_EXTERNAL_URL`, `SITE_URL` | Public URLs must match the proxy. |
| Auth | `DISABLE_SIGNUP`, `PASSWORD_MIN_LENGTH`, `RATE_LIMIT_HEADER` | PINs are 6 digits. |
| Functions | `FUNCTIONS_VERIFY_JWT` | Keep the default; functions verify the caller themselves. |
| Push | `FCM_SERVICE_ACCOUNT_JSON`, `VAPID_*` | Optional; in-app works without them. |
| Staff CORS | `ALLOWED_ORIGINS` | Comma-separated origins of the web app allowed to call `admin-users` and `report-assistant` from a browser. Empty keeps `*` (logged once). When set, list every address staff use: from any other one, user management and the assistant fail with a connection error. |
| Checkout CORS | `PUBLIC_ALLOWED_ORIGINS`, `PAYMENT_REDIRECT_BASE_URL` | Comma-separated origins whose pages may start a payment (`payment-intent`, `pass-renewal-intent`). Empty = the origin of `PAYMENT_REDIRECT_BASE_URL`; when set it replaces that origin. See below. |
| Storage | `GLOBAL_S3_BUCKET`, keys, `FILE_SIZE_LIMIT` | Local filesystem driver by default. |

Flutter build-time configuration is **not** read from `.env`; pass
`--dart-define=SUPABASE_URL` / `SUPABASE_ANON_KEY` (plus optional push keys).

### Checkout origins

The browser pages that start a payment are `/evidence` (`payment-intent`) and
`/renew` (`pass-renewal-intent`), both in the Flutter web build. A page on any
other origin gets no `Access-Control-Allow-Origin` and its POST is refused with
403 `OriginNotAllowedError` before any RPC or gateway call. The browser hides
that body, so the customer sees a connection error: look for the outcome in
`docker compose logs functions`.

- The value must match the address bar: scheme, host and port
  (`https://parking.example.com` and `https://www.parking.example.com` differ).
  Paths and trailing slashes are ignored.
- `*` and other invalid entries are ignored and logged. If no valid origin is
  left, every browser is refused.
- Requests without an `Origin` header (native app, `curl`) keep working. CORS is
  not authentication: the link token, the throttle and the Wompi signatures are
  what protect these endpoints.
- With both variables empty, payments are off: the functions always answer a 503
  that any page can read.

### CORS behind the gateway

Envoy's virtual host echoes every origin and answers preflights itself, which
would override `ALLOWED_ORIGINS` and `PUBLIC_ALLOWED_ORIGINS`. The
`functions-v1-own-cors` route in `lds.template.yaml` turns that off for
`payment-intent`, `pass-renewal-intent`, `admin-users` and `report-assistant`.

- Keep the route when refreshing the template, and its list equal to
  `functions/_shared/function_cors.ts` (a Deno test checks both).
- `functions/main` adds the same headers when it answers for a function that did
  not run or crashed (invalid JWT, boot error, timeout), so an expired session
  still reads as a 401. Keep the `withFunctionCors` call when refreshing it.
- Errors produced by Envoy itself (runtime down, unknown `sb_` key) carry no CORS
  headers on these four routes: a browser shows them as a connection error.
- A header added to every request of the web client must also be added to
  `_shared/cors.ts`, or the preflight fails.
- The unused `kong.yml` has no equivalent: its `cors` plugin would answer `*`.
- After changing the template or these functions, run
  `docker compose restart api-gw functions`. A changed variable needs
  `docker compose up -d functions`.

## 5. Operations

```bash
docker compose ps                                  # health
docker compose logs -f --tail=100 api-gw rest      # follow
docker compose restart functions                   # after editing an Edge Function
docker compose run --rm supabase-migrate           # apply new migrations (see runbook-deploy.md)
docker exec -it supabase-db psql -U supabase_admin -d parking
docker compose exec -T db psql -U postgres -d parking -c "select 1"
```

Health endpoints through the gateway:

- `GET /auth/v1/health` → `{"name":"GoTrue", ...}`
- `GET /rest/v1/` (with apikey) → OpenAPI document
- `GET /storage/v1/status` → storage status

## 6. Monitoring and diagnostics

```bash
sh supabase/healthcheck.sh     # services, HTTP endpoints, backlog; exit 1 on failure
sh supabase/diagnostics.sh     # tables/rows/sizes, stuck sessions, shifts, backlog
```

Admins can also open `/diagnostics` in the app for the same counters plus the
client error reports (no shell access needed).

`healthcheck.sh` verifies running services, `/auth/v1/health`, a REST query and
`/storage/v1/status`, then warns about sessions open >48 h, shifts open >12 h,
notifications that exhausted their push attempts, a push backlog (only when
push is configured), failed WhatsApp messages, client error reports and an
oversized idempotency table.
It fails when a migration of this checkout is not applied or `supabase-jobs` is
down.
Set `HEALTHCHECK_WEBHOOK` to a Slack-compatible endpoint. It gets every failure
and, at most every six hours, the warnings nobody would see: no backup in 26 h,
disk at 90 %, a scheduled job that keeps failing or stopped running.
Before a deploy, `sh supabase/preflight.sh` checks `.env` and the host.

Client errors are stored in `public.client_error_reports` (admins can select
them; the app reports via `rpc/report_client_error`, throttled and bounded).
Edge Functions log one JSON line per request (`fn`, `action`, `status`, `ms`,
plus counts), so `docker compose logs functions | grep '"ok":false'` finds
failures.

Recommended crons:

```cron
*/5 * * * * cd /opt/parking && HEALTHCHECK_WEBHOOK=... sh supabase/healthcheck.sh >> /var/log/parking-health.log 2>&1
```

## 7. Migrations

- `supabase/migrations/*.sql` is the only schema owner; applied in filename
  order by `supabase-migrate` and recorded in `public.schema_migrations`.
- Files are **append-only**: never edit an applied migration, add a new one.
- `0023+` are the multi-site migration; they are additive and reversible in the
  sense that old clients ignore the new columns.
- New tables must ship grants + RLS **before** PostgREST can see them; writes
  go through `security definer` RPCs.

## 8. Scheduled work

| Job | Where | Frequency |
|---|---|---|
| Pass renewal, expiry/overstay alerts, stale-notification/reservation/client-error/audit/WhatsApp purge, idempotency purge, push flush, WhatsApp dispatch | `supabase/notifications-cron.sh` (host cron) or `pg_cron` when available | every minute / daily |
| Evidence retention (deletes objects + rows) | `supabase/evidence-archive.sh` → `functions/evidence-archive` | daily, after the backup |
| Database + storage backup | `supabase/backup.sh` | nightly (see `setup-cloud.md`) |
| Restore drill | `supabase/restore-drill.sh` (scratch DB, no downtime) | monthly |
| Real restore | `supabase/restore.sh` (see `runbook-restore.md`) | as needed |

- **LPR expiry**: `expire_lpr_events()` runs in `jobs.sh` and the host cron;
  it ages out stale pending reads and confirms unpaid exits whose session the
  desk closed. `evidence-archive` calls `purge_lpr_events(30)` daily and
  deletes the orphan snapshots it returns.

- **Barrier commands**: `expire_barrier_commands()` in `jobs.sh` and the host
  cron (set `JOBS_INTERVAL_SECONDS=30` on sites with barriers so an
  undelivered command alerts quickly); `purge_barrier_events(365)` keeps a
  year of openings. The `firmware` bucket is private and served only by the
  gateway.

- **Bay sensors**: `evaluate_bay_mismatches()` and `purge_bay_sensor_events()`
  run in `jobs.sh` and the host cron; keep `JOBS_INTERVAL_SECONDS=60` so the
  grace window and the discrepancy alerts stay meaningful. Sensors are
  advisory and never touch capacity or sessions; see `bay-sensors.md`.

## 9. Scaling notes

- The DB is the bottleneck for writes (capacity locks are per category).
  Vertical scaling plus `supavisor` pooling covers many lots.
- Evidence photos are the main disk consumer: archive old objects and prune
  rows when you do.
- Files are on the local disk driver. For multiple hosts, switch Storage to S3
  (`GLOBAL_S3_BUCKET` + S3 env) before scaling horizontally.
- Realtime connections are per authenticated client; the default stack handles
  a single parking lot comfortably.

## 10. CI

`.github/workflows/ci.yml` runs on `main`, `feature/**` and PRs:

1. `flutter analyze`, `flutter test`, `flutter build web --release` (pinned
   beta SDK).
2. `docker compose config -q` with generated secrets.
3. `supabase/tests/run.sh` against `supabase/postgres` (migrations + RPC/RLS
   regressions).
4. `supabase-e2e`: brings the real stack up, creates the admin, runs
   `supabase/tests/e2e.sh` (API-level: login → check-in → check-out → report →
   history) and then the Flutter e2e (`test/integration/supabase_flow_test.dart`,
   pure-Dart client) against the same server.

## Second stack

Compose container names use `${CONTAINER_PREFIX:-supabase}` and the gateway,
Studio, Postgres and pooler host ports are overridable (`API_GW_HTTP_PORT`,
`STUDIO_PORT`, `POSTGRES_PORT`, `POOLER_PROXY_PORT_TRANSACTION`). Set
`CONTAINER_PREFIX=e2e COMPOSE_PROJECT_NAME=e2e` plus different ports to run an isolated e2e stack;
the `realtime-dev.supabase-realtime` network alias stays stable for Envoy/Kong.
