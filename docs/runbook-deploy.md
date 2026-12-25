# Deploy runbook

How to take an existing installation to a new version, check it, and go back.
Rehearsed on 2026-12-24 from migration `0167` to `0193` in throwaway containers,
with made-up data (150,000 and 600,000 sessions). Your server has other hardware
and other data: read the times as a guide.

**Close the site while you do this.** Pick a quiet hour and tell the operators.
The app keeps queueing check-ins and check-outs offline; cash actions, barriers,
cameras and online payments stop.

| Step | 150,000 sessions | 600,000 sessions |
|---|---|---|
| Stop the entry points | 10 s | same |
| Backup | 1–2 s, plus the photos | 3 s, plus the photos |
| Migrations `0168`–`0193` | 11 s | 45 s |
| of which `0178`, which blocks everything | 7.5–8.3 s | 41 s |
| `VACUUM (ANALYZE)` | 0.3 s | 1.7 s |
| Start | 11 s | same |
| **Site closed** | **about 35 s** | **about 1 min 15 s** (sum) |

The photos were almost empty in the rehearsal: `du -sh supabase/volumes/storage`
tells you how much the backup has to compress. Plan **15 minutes** with checks,
and 30 if you have to go back.

`0178` rewrites every row of `parking_sessions` under an `ACCESS EXCLUSIVE`
lock (about 0.07 s per 1,000 sessions here, more on a slow disk). Near its end it
also locks the tables of GoTrue and Storage, so nobody can sign in or upload. With
the API open, requests wait up to 8 s and then fail, and PostgREST can answer 503
for a moment. That is why the API is closed first.

## 1. Prepare (site open)

```bash
cd /opt/parking
git status --short                              # must be empty
git rev-parse HEAD | tee ../parking-previous    # the version to go back to
git fetch origin
# Only host scripts: nothing that is running uses them.
git checkout origin/main -- supabase/preflight.sh supabase/check-secrets.sh \
  supabase/backup.sh supabase/generate-env.sh .env.example
sh supabase/backup.sh
sh supabase/preflight.sh
docker compose pull
```

- `preflight.sh` changes nothing and never prints a value. Fix every `FAIL`, read
  every `WARN`. On a LAN without HTTPS run `PREFLIGHT_LOCAL=1 sh supabase/preflight.sh`.
- Need free disk for a second copy of the database and the photos.
- Copy the backup and `.env` to another machine. The backup does not have `.env`.
- Try the backup: `sh supabase/restore-drill.sh backups/<stamp>` (no downtime).

## 2. Deploy (site closed)

```bash
# 1. Close the site. Also stop the host timers, or comment the crontab lines.
systemctl stop parking-cron.timer parking-healthcheck.timer parking-backup.timer
docker compose stop api-gw functions supabase-jobs

# 2. The backup to go back to. Write down its name. It must end with
#    "backup written to backups/<stamp>".
sh supabase/backup.sh

# 3. New code and migrations.
git switch --detach origin/main
docker compose run --rm supabase-migrate >../parking-deploy.log 2>&1; echo "exit $?"
grep -E 'NOTICE:  (sessions|passes)|FAILED|ERROR' ../parking-deploy.log
```

Go on only with `exit 0`. Read the two notices:

- `0178`: *sessions left with a category of another lot: N (M open ones…)*. The M
  open ones are charged as before the upgrade. Nothing to do.
- `0190`: *passes that renew a pass of another lot: N*. If N is not 0, those passes
  hide the renewal of a pass of another lot. Nothing was changed; list them and
  decide with the admins of both lots:

  ```sql
  select c.id, c.lot_id, p.id as renews, p.lot_id as of_lot
    from monthly_passes c join monthly_passes p on p.id = c.renewed_from_id
   where c.lot_id <> p.lot_id;
  ```

```bash
# 4. 0178 leaves one dead row per session: clean and refresh the statistics.
docker compose exec -T db psql -U postgres -d parking \
  -c 'vacuum (analyze) public.parking_sessions'

# 5. Open the site. The restart is needed: a running container does not see
#    the new gateway template, functions or jobs script.
docker compose up -d
docker compose restart api-gw functions supabase-jobs
systemctl start parking-cron.timer parking-healthcheck.timer parking-backup.timer
```

`push-dispatch` changed with `0193`: here the restart of `functions` deploys it. On
Supabase Cloud deploy it with the CLI
(`supabase functions deploy push-dispatch`).

6. Publish the new web build and Android app. The app that is already installed
   keeps working.

## 3. Check

```bash
sh supabase/healthcheck.sh      # 0 failures; names any migration not applied
```

In the app, as an operator: sign in, look at the open shift (same expected cash as
before), charge a car that was inside before the deploy, check a car in, open a
photo. As an admin: `/reports` for yesterday (same total) and `/diagnostics`.
Open the web app from every address the staff use and open `/users`: a wrong
`ALLOWED_ORIGINS` shows there as a connection error.

Do not run `supabase/tests/e2e.sh` here: it charges a made-up car and that money
stays in the reports.

## 4. If a migration fails

`exit` is not 0 and the log says `FAILED: <file> was rolled back`. That file left
nothing behind; the ones before it stay. The old functions and app work with that
state.

- `lock timeout`: something was still using the table. Check that the site is
  closed and run the same command again.
- Any other error: keep the log and go back (section 5).
- Running it again is always safe. If the terminal closed in the middle, the next
  run waits until the database has undone the unfinished file.

## 5. Go back

### Only the code (keeps every sale)

Try this first. No function or table right that the old version uses was removed
between `0167` and `0193`.

```bash
docker compose stop api-gw functions supabase-jobs
git switch --detach "$(cat ../parking-previous)"
docker compose up -d
docker compose restart api-gw functions supabase-jobs
```

Publish the previous web build. The database stays at `0193`.

### Code and database

**Everything recorded after the backup of step 2 is lost**: write down the sales and
open cars first. Takes about 40 s at 150,000 sessions, plus the photos.

```bash
cp supabase/restore.sh supabase/restore-next.sh   # the old restore.sh fails here
docker compose stop api-gw functions supabase-jobs
git switch --detach "$(cat ../parking-previous)"  # BEFORE the restore
RESTORE_CONFIRM=yes sh supabase/restore-next.sh backups/<stamp>
docker compose restart api-gw functions supabase-jobs
```

Switch the code first: the restore starts the stack, and the new code would apply
the migrations again. The replaced database stays as `parking_before_<stamp>` until
you delete it (the script prints the command). Details in
[`runbook-restore.md`](runbook-restore.md).
