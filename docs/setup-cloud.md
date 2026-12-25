# Cloud / production setup

The supported production shape is **one VM running this Compose stack** behind a
TLS reverse proxy. The database, auth, storage, realtime and Edge Functions all
live on that host; the Flutter clients speak HTTPS to the gateway only.

```mermaid
flowchart TB
  subgraph clients
    android[Android app]
    web[Web PWA]
  end
  dns[(DNS: parking.example.com)]
  dns -.-> proxy

  subgraph vm["VM (Ubuntu 24.04)"]
    proxy["Caddy / Nginx<br/>:80 :443 (TLS)"]
    gw["Envoy gateway<br/>127.0.0.1:8000"]
    studio["Studio (loopback / SSH tunnel only)"]
    auth[GoTrue]
    rest[PostgREST]
    storage[Storage API]
    realtime[Realtime]
    fn[Edge Functions]
    db[("PostgreSQL 17<br/>volumes/db/data")]
    files[("Storage volume<br/>evidence + branding")]
  end

  backup[(Offsite backup<br/>pg_dump + storage tar)]

  android -->|HTTPS 443| proxy
  web -->|HTTPS 443| proxy
  proxy --> gw
  gw --> studio & auth & rest & storage & realtime & fn
  auth & rest & storage & realtime & fn --> db
  storage --> files
  db --> backup
  files --> backup
```

## 1. Sizing

Full sizing, capacity math (video evidence), network, security and the go-live
checklist: [`deployment-requirements.md`](deployment-requirements.md).

| Installation | vCPU | RAM | Disk | Notes |
|---|---|---|---|---|
| 1 site, ~100 vehicles/day | 2 | 4 GB | 40 GB SSD | Comfortable; DB and app on the same host. |
| 2–3 sites | 4 | 8 GB | 80 GB SSD | Backups on a separate disk/offsite. |
| Evidence-heavy (>2 GB/month) | 4 | 8 GB | 160 GB SSD | Archive photos periodically (see retention). |

Evidence photos dominate disk usage (JPEG/PNG up to 5 MB each). PostgreSQL
growth is small by comparison.

## 2. Provision the VM

Ubuntu 24.04 LTS, a non-root user with sudo, and Docker Engine + Compose v2:

```bash
sudo apt update && sudo apt install -y ca-certificates curl git
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker "$USER"       # log out/in afterwards
```

Firewall: expose only `22`, `80`, `443`. **Do not expose `5432`, `6543` or
`8000` to the internet.**

```bash
sudo ufw allow 22/tcp && sudo ufw allow 80/tcp && sudo ufw allow 443/tcp
sudo ufw enable
```

## 3. Clone and configure

```bash
sudo mkdir -p /opt/parking && sudo chown "$USER" /opt/parking
git clone <repo> /opt/parking
cd /opt/parking

cp .env.example .env
sh supabase/generate-env.sh
```

Then edit `.env` for production:

```ini
# Public URL clients (and GoTrue redirects) use
SUPABASE_PUBLIC_URL=https://parking.example.com
API_EXTERNAL_URL=https://parking.example.com/auth/v1
SITE_URL=https://parking.example.com
ADDITIONAL_REDIRECT_URLS=https://parking.example.com

# Bind host ports to loopback only: the proxy is the only public entry.
API_GW_HTTP_PORT=127.0.0.1:8000
# POSTGRES_PORT stays a plain number (5432); its address goes here.
POSTGRES_BIND_ADDRESS=127.0.0.1
POOLER_PROXY_PORT_TRANSACTION=127.0.0.1:6543
# One TLS proxy in front: count login attempts per user, not per proxy.
ENVOY_XFF_TRUSTED_HOPS=1

# Every address staff open the web app from
ALLOWED_ORIGINS=https://parking.example.com

# Security
PASSWORD_MIN_LENGTH=6
RATE_LIMIT_HEADER=X-Forwarded-For
DISABLE_SIGNUP=true

# Optional integrations
# one-line Firebase service account (no comment after a value: the scripts read it)
FCM_SERVICE_ACCOUNT_JSON=
VAPID_PUBLIC_KEY=
VAPID_PRIVATE_KEY=
VAPID_SUBJECT=mailto:ops@example.com
```

Keep `.env` readable only by the service user:

```bash
chmod 600 .env
```

## 4. Start the stack

```bash
sh supabase/preflight.sh                 # fix every FAIL first
docker compose up -d
docker compose ps                        # all healthy
docker compose logs --tail=20 supabase-migrate
sh supabase/create-operator.sh admin <a-6-digit-pin> admin
```

Change that PIN from the app (`/users`) before handing the system over.

## 5. TLS reverse proxy

Caddy is the least-effort option (automatic Let's Encrypt certificates):

```caddyfile
parking.example.com {
    encode zstd gzip

    # Studio is bound to 127.0.0.1:3000 in compose: reach it through an SSH
    # tunnel instead of publishing it.
    @studio path /project* /api/mcp* /mcp*
    basic_auth @studio {
        admin <bcrypt-hash>       # caddy hash-password
    }

    reverse_proxy 127.0.0.1:8000
}
```

Notes:

- Realtime uses websockets under `/realtime/v1/`; Caddy/Nginx proxy these
  transparently. For Nginx add `proxy_set_header Upgrade $http_upgrade;` and
  `proxy_set_header Connection "upgrade";`.
- Allow uploads up to 60 MB (`client_max_body_size 60m;` in Nginx) so evidence
  videos fit.
- Android **release** builds must use the HTTPS URL (cleartext is blocked).

## 6. Backups

`supabase/backup.sh` dumps the database and tars the Storage volume into
`backups/<timestamp>/` of the installation (it takes no destination argument);
`supabase/restore.sh` restores it (destructive, guarded by `RESTORE_CONFIRM=yes`).
Set the retention and the offsite copy in `.env`; without `BACKUP_REMOTE` the
backups are lost with the server:

```ini
BACKUP_KEEP=14
BACKUP_REMOTE=remote:parking-backups
```

```bash
# every night at 02:30; run it as root, the photos belong to root
30 2 * * * cd /opt/parking && sh supabase/backup.sh >> /var/log/parking-backup.log 2>&1
```

**Drill the restore monthly** (safe: it restores into a scratch database and
never touches production):

```bash
sh supabase/restore-drill.sh
```

A real restore (destructive) and the post-restore checklist live in
[`runbook-restore.md`](runbook-restore.md). Back up before every upgrade and
before rotating secrets.

## 7. Scheduled jobs

Run the notification/retention script every minute from the host:

```bash
# Optional on a VM: the `supabase-jobs` compose service already runs these
# tasks every 5 minutes inside the stack. Use system cron only if you want the
# faster cadence or the push/WhatsApp dispatch from the host:
* * * * * cd /opt/parking && sh supabase/notifications-cron.sh >> /var/log/parking-cron.log 2>&1
# daily, after the 02:30 backup; sites with retention_days = 0 are skipped
40 3 * * * cd /opt/parking && sh supabase/evidence-archive.sh >> /var/log/parking-evidence.log 2>&1
```

It renews monthly passes, raises expiry/overstay alerts, purges stale
notifications, expired reservations, old client error reports and the audit log
(365 days), cleans idempotency keys, and flushes pending push notifications.
The daily evidence job deletes photos past each site's `evidence_retention_days`
(zero keeps them forever). If your Postgres image supports `pg_cron`, the same jobs
can run inside the database (see
[`../README.md#data-retention`](../README.md#data-retention)).

## 8. Push notifications

- **Android (FCM)**: create a Firebase project, download the service account
  JSON, put it in `.env` as a single line under `FCM_SERVICE_ACCOUNT_JSON`,
  restart `functions`, and build the app with `FCM_ENABLED=true` plus the
  `FIREBASE_*` dart-defines.
- **Browser (VAPID)**: `npx web-push generate-vapid-keys`, put the keys in
  `.env`, restart `functions`, rebuild the web app with
  `--dart-define=WEB_PUSH_VAPID_PUBLIC_KEY=<public>`. Service workers require
  HTTPS (you have it). Users enable it from the inbox.

## 9. Monitoring

```bash
sh supabase/healthcheck.sh          # 0 = healthy, 1 = something is down
sh supabase/diagnostics.sh          # support snapshot
```

Cron it every 5 minutes with `HEALTHCHECK_WEBHOOK` pointing at your alert
channel; the script posts hard failures and, every six hours, an old backup, a
full disk or scheduled jobs that do not run. Pair it with an
external uptime check on `https://parking.example.com/auth/v1/health` (it needs
the `apikey` header) and a daily look at `client_error_reports` from Studio.

## 9b. WhatsApp Cloud API (optional)

Automated customer messages go through Meta, not the phone:

1. Create a Meta app with the WhatsApp product, add a sender number and get its
   **phone number id** and a permanent **system-user token**.
2. Create the message templates you need (Spanish/English as needed):
   - `receipt` with body params `{{1}}` plate, `{{2}}` amount, `{{3}}` ticket.
   - `pass_expiry` with `{{1}}` plate, `{{2}}` date.
   - `vehicle_ready` with `{{1}}` plate (open session, "ready for pickup").
   - `reservation_confirmed` (`{{1}}` name, `{{2}}` plate, `{{3}}` until,
     `{{4}}` lot) and `reservation_reminder`; `reservation_cancelled`;
     `waitlist_offer` (`{{1}}` name, `{{2}}` plate, `{{3}}` deadline,
     `{{4}}` lot, `{{5}}` code).
   - `pass_renewal_link` for monthly pass auto-renewal: body
     "Hola {{1}}, la mensualidad del vehiculo {{2}} vence el {{3}}. Renuevala
     por {{4}} aqui:" and a **URL button** whose base is
     `https://<APP_URL>/renew?t=` (the queued token is the button parameter).
3. Put the values in `.env` (`WHATSAPP_TOKEN`, `WHATSAPP_PHONE_NUMBER_ID`,
   optional `WHATSAPP_API_VERSION`/`WHATSAPP_TEMPLATE_*`, including
   `WHATSAPP_TEMPLATE_PASS_RENEWAL`) and restart `functions`.
4. Enable **WhatsApp automático** in the site settings. From then on the
   receipt/pass actions enqueue rows in `whatsapp_messages`; the cron calls
   `whatsapp-dispatch`, which retries up to 3 times and marks failures.
5. Delivery metrics per day are in the revenue report (`report_whatsapp`).
6. Watch the queue in `/diagnostics` (WhatsApp section, with the failure
   reason) or with SQL:
   `select status, count(*) from whatsapp_messages group by status;`
   `healthcheck.sh` also warns when messages failed after 3 attempts.

Without credentials the dispatcher returns `{configured:false}` and the app
keeps opening `wa.me` on the device.

## 9c. Online payments (optional)

Set the `WOMPI_*` keys and the address where customers open the web app:

```ini
PAYMENT_REDIRECT_BASE_URL=https://parking.example.com
PUBLIC_ALLOWED_ORIGINS=              # empty = only the origin above
```

Only that origin may start a payment from a browser. Fill
`PUBLIC_ALLOWED_ORIGINS` only when customers also use another address (for
example `www.`), and then list every origin, including the first one. Use the
address of the **web app**, with its port if it has one, not the API's. Details
in [`infrastructure.md`](infrastructure.md#checkout-origins).

## 10. Android release

```bash
flutter build appbundle --release \
  --dart-define=SUPABASE_URL=https://parking.example.com \
  --dart-define=SUPABASE_ANON_KEY=<ANON_KEY> \
  --dart-define=FCM_ENABLED=true \
  --dart-define=FIREBASE_API_KEY=... \
  --dart-define=FIREBASE_APP_ID=... \
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=... \
  --dart-define=FIREBASE_PROJECT_ID=...
```

Sign with your own keystore (`android/key.properties`, never committed) and
distribute through Play/internal track or MDM. The release manifest forbids
cleartext traffic, hence the HTTPS requirement.

## 11. Upgrades

Follow [`runbook-deploy.md`](runbook-deploy.md): preflight, backup with the site
closed, migrations, checks and the way back. Do not run
`supabase/tests/e2e.sh` against production: it charges a made-up car.

Manual API calls must send the active site: `-H "x-lot-id: <lot id>"` (the
Flutter app and both e2e suites do it for you).

## 12. Hardening checklist

- [ ] `chmod 600 .env`; secrets only in `.env` (or your secret manager);
      `sh supabase/check-secrets.sh` is clean.
- [ ] Only 22/80/443 open; gateway and DB bound to `127.0.0.1`.
- [ ] Studio protected (basic auth or IP allowlist).
- [ ] Unique 6-digit PIN per operator; rotate the bootstrap admin PIN
      (`sh supabase/rotate-pin.sh`, see [`runbook-secrets.md`](runbook-secrets.md)).
- [ ] `DISABLE_SIGNUP=true`; `FUNCTIONS_VERIFY_JWT` left at its default.
- [ ] Nightly backups + offsite copy + a restore drill on record.
- [ ] Cron script running (check `/var/log/parking-cron.log`).
- [ ] Uptime check on `https://parking.example.com/auth/v1/health`.
- [ ] Android builds signed and HTTPS-only.

## Supabase Cloud instead of a VM

The repository is built for self-hosting: migrations create roles/policies for
the Compose image, `admin-users`/`push-dispatch` run on the Edge Runtime, and
`backup.sh` assumes local volumes. Using Supabase Cloud is possible but needs
adaptation (apply `supabase/migrations` with `psql` against the Cloud
connection string, deploy the functions with the Supabase CLI, re-create the
storage buckets, and re-point `.env` values). The VM path above is the
supported one; if you go Cloud, keep the SQL suite in CI against a throwaway
project before pointing production at it.

### Hosted project checklist (Supabase Cloud)

A new hosted project is **empty**: the app can reach it (`/auth/v1/health`
returns 200) but every table fails with `PGRST205 Could not find the table` and
login answers `invalid_credentials` because there is no schema or kiosk user
yet. Opening `/rest/v1/` with the publishable key returning "Secret API key
required" is normal (that root is admin-only).

1. Project Settings → Database: copy the **session** connection string (port
   5432) and the database password.
2. Apply every migration (the same files the Compose stack uses):
   ```bash
   sh supabase/apply-cloud.sh \
     "postgresql://postgres:<password>@db.<ref>.supabase.co:5432/postgres?sslmode=require"
   ```
   If a previous attempt left a partial `public` schema, reset it first as
   `postgres`:
   ```sql
   drop schema public cascade;
   create schema public;
   grant usage on schema public to anon, authenticated, service_role;
   ```
3. Create the kiosk admin with a **secret** key (`sb_secret_...` or the
   service_role JWT — never the publishable key, never in the app):
   ```bash
   sh supabase/create-cloud-operator.sh https://<ref>.supabase.co \
     <secret-key> admin <6-digit-pin> admin
   ```
   The `auth.users` trigger mirrors the profile into `public.users` and joins
   the default lot.
4. Build/run the clients with the project URL and the **publishable** key:
   ```bash
   flutter run -d <device> \
     --dart-define=SUPABASE_URL=https://<ref>.supabase.co \
     --dart-define=SUPABASE_ANON_KEY=sb_publishable_...
   ```
5. Deploy the Edge Functions the app calls (`admin-users`, `evidence-archive`,
   `push-dispatch`, `whatsapp-dispatch`) with the Supabase CLI; they are not
   part of the SQL migrations.
6. Check the bucket policies exist (`evidence`, `branding`) and run the SQL
   suite against a throwaway cloud project before pointing production at it.
