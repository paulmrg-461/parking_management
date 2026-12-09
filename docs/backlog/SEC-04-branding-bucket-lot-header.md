# SEC-04: Branding bucket policy and the `x-lot-id` header

Priority P1 | Size S (verify first; may need a fix) | Depends on: none | Status: todo

## Goal
Prove that lot admins can (and only they can) upload branding images, or fix
the policy if Storage does not forward `x-lot-id`.

## Context
`0003_storage_buckets.sql:33-34` writes policies on the `branding` bucket
with `public.is_admin()`. Since `0153`, `is_admin()` = platform admin OR admin
of the lot in the `x-lot-id` header (`lot_from_header()`). AGENTS.md section 5
says Storage and Realtime must NOT rely on headers because "headers are
stripped"; they use membership checks (`can_read_evidence()`, `can_read_lot()`).
If Storage drops the header, `is_admin()` is false for lot admins (uploads
fail) or, worse, a fallback might be too broad. The app uploads from
`lib/features/settings/infrastructure/parking_settings_remote_data_source.dart`
(`uploadLogo` ~line 93, `uploadCover`) and then calls `set_branding_logo`
(`0027`) / `0101_branding_cover.sql`.

## Scope
Touch: new migration (only if the check fails), `supabase/tests/rpc_test.sql`,
`docs/agent-memory.md`.

## Steps
1. Read the storage policies on `branding` (latest definitions:
   `grep -n "branding" supabase/migrations/*.sql`).
2. In the throwaway DB, simulate Storage: `set local role authenticated;`
   set JWT claims for a lot-admin user (see how `rpc_test.sql` does it) WITHOUT
   setting `request.headers`; check whether `is_admin()` is true.
3. If false: replace the write policy with a header-free check, e.g. an
   explicit function `public.can_manage_branding()` that is true for platform
   admins or for any user with `lot_members.role = 'admin'` in ANY lot, and
   make the object name carry the lot (`lot-<id>/logo.png`) with a policy
   that checks `lot_members` for that `<id>`. Update `set_branding_logo` /
   cover RPC and the client path accordingly.
4. If true (header is available): add the SQL test that documents it and
   stop; note it in `docs/agent-memory.md`.
5. Grants: `revoke all ... from public, anon; grant execute ... to authenticated;`.

## Acceptance criteria
- [ ] SQL test: lot admin allowed, operator denied, anon denied, admin of
      another lot denied for this lot's object.
- [ ] Finding documented in `docs/agent-memory.md`.

## Tests to add
SQL tests as above (before the final `rollback;`).

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
```

## Pitfalls
- The bucket is public-read (`branding` read policy); do not change reads.
- The real Storage service may differ from the SQL simulation: if you changed
  the policy, ask the human to run a manual upload on the dev stack.
