# Restore runbook

How to prove a backup is good (drill) and how to bring a production instance
back after data loss or a bad deploy.

- **RPO** (data you can lose): up to the last successful `backup.sh`, nightly
  by default — schedule it more often if that is not acceptable.
- **RTO** (time to be back): ~15–30 min on the standard VM (restore + restart +
  smoke test), most of it waiting for services.
- A backup contains **the database and the Storage volume** and a `manifest.txt`.
  It does **not** contain `.env` (secrets). Keep that separate and backed up.

## 1. Monthly drill (safe, no downtime)

Restores a backup into a scratch database the same way as the real restore, compares schema, RPCs, RLS
policies, grants and row counts against the live database, checks the storage
archive, then drops the scratch database.

```bash
cd /opt/parking
sh supabase/restore-drill.sh                # takes a fresh backup first
sh supabase/restore-drill.sh backups/<stamp> # or an existing one (differences are printed, not failed)
```

Expected output ends with `restore drill OK: … is restorable`. Record the date
and result; investigate any `FAIL:` line before the next release.

What it verifies:

| Check | Why |
|---|---|
| `pg_restore` exits cleanly | The dump is not corrupt and every extension exists. |
| `schema_migrations` matches | The backup has the schema the app expects. |
| Core RPCs exist | `check_in`, `check_out`, `dashboard_today`, `report_revenue`, `list_audit_log`, `current_lot_id`. |
| RLS policy count matches | Data isolation survived the dump. |
| `authenticated` table grants | The app can read its tables after the restore. |
| Owners of tables and functions | GoTrue and Storage can migrate; no function runs as superuser. |
| An operator calls two RPCs | Roles, grants and RLS work together. |
| Row counts per table | Data is complete (users, lots, categories, sessions, shifts, …). |
| Storage archive entries | Photos/branding objects are present. |

## 2. Restore a production instance

> Destructive. Take a backup of the current state first, even if it is broken:
> `sh supabase/backup.sh`.

```bash
cd /opt/parking

# To go back to an older version, check out that version first: see
# runbook-deploy.md, section 5.
RESTORE_CONFIRM=yes sh supabase/restore.sh backups/<stamp>
docker compose ps                    # wait for healthy
docker compose logs --tail=20 supabase-migrate
```

`restore.sh` checks the checksums, stops the gateway and everything that writes, and restores into
a **new** database as `supabase_admin` with the original owners. Only when that
worked it swaps the names. If anything fails before, the current database is
untouched and the services start again. The replaced data stays as
`parking_before_<stamp>` and `supabase/volumes/storage.before_<stamp>` until you
delete it, so the disk needs room for both.

At the end `supabase-migrate` applies the migrations of the checkout that the
backup does not have (the script prints how many). The script waits for them, uploads
and deletes a small photo through the API, and only then says `restore complete`.

Two things a restore must repair, and the script does:

- **Addresses.** The containers come back with other addresses. A gateway that keeps
  running may send photos to the old address of Storage for minutes (503, and 502
  for the cameras). If you ever recreate containers by hand and see that:
  `docker compose restart api-gw`.
- **Types of the photos.** Storage keeps the type and cache header of each file in
  extended attributes, which the archive does not have. The script writes them again
  from the database. Without them every old photo and video is served as
  `application/octet-stream` and without its cache time.

Rehearsed on 2026-12-24: 32 s for 150,000 sessions, almost without photos, migrations
and upload check included.

### Verification checklist

```bash
sh supabase/healthcheck.sh          # services, endpoints, backlog, no failures
sh supabase/diagnostics.sh          # counts and stuck work
```

In the app: log in, check the dashboard occupancy, open `/reports`, `/audit`
and `/diagnostics`, and close one test plate end to end. Then tell operators
the system is back.

### On a new host

1. Install Docker and clone the repository at the same version.
2. Copy the saved `.env` back. Without it, `generate-env.sh` makes new keys: every
   device must log in again and the apps need a build with the new `ANON_KEY`.
3. `docker compose up -d`, then restore the DB + storage as above.
4. Recreate host cron jobs (`notifications-cron.sh`, `evidence-archive.sh`,
   `backup.sh`, `healthcheck.sh`).
5. Point DNS/proxy at the new host and run the checklist.

## 3. If the restore fails

- `RESTORE FAILED`: nothing changed. Read the `pg_restore` line above it, free disk
  space or try another backup.
- `RESTORE INCOMPLETE`: the data is restored, but the photos are not, a migration
  failed or uploads do not work. The message says which. Follow it.
- To undo a restore that worked, stop the services and swap the names back
  (`alter database … rename to …` as `supabase_admin`, from the `postgres`
  database), and move `storage.before_<stamp>` back.
- Backups made before 2026-12-24 are fine, photos included. The old `restore.sh` is not: over a
  database with newer migrations it left a mix of both. Always use the new one.
- Escalate with: `diagnostics.sh` output, `docker compose logs db`, the
  `manifest.txt` of both backups, and the failing `pg_restore` lines.

## 4. Cadence

| Task | Frequency | Owner |
|---|---|---|
| Nightly backup + offsite copy | daily 02:30 | cron |
| Restore drill | monthly | whoever is on call |
| Full disaster-recovery rehearsal on a scratch VM | before each major release | tech lead |
| Rotation of the bootstrap admin PIN and secrets review | quarterly | admin |
