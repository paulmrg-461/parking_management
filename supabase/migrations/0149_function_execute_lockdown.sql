-- Security: SECURITY DEFINER functions are closed by default.
--
-- Postgres grants EXECUTE on every new function to PUBLIC, and the Supabase
-- image adds default ACLs that grant it to anon/authenticated as well. Many
-- migrations never revoked it, so `anon` could call (through PostgREST
-- /rpc) the retention jobs (`purge_audit_log(0)` wipes the audit trail), the
-- notification/renewal jobs, and the idempotency cache
-- (`replay_idempotent` returns another user's cached check-in/check-out
-- response; `remember_idempotent` poisons it). Most staff RPCs refuse anon
-- in their body, but that is one forgotten `require_app_user()` away from a
-- leak.
--
-- This migration:
--   1. sweeps every SECURITY DEFINER function in `public`:
--      * the public flows and the read-only RLS/Storage helpers keep anon
--        (explicit grant, no PUBLIC) — the allowlist below, mirrored by the
--        regression test in supabase/tests/rpc_test.sql;
--      * jobs, the idempotency cache and trigger functions lose PUBLIC, anon
--        and authenticated (jobs.sh runs as postgres; service_role keeps
--        them for an external scheduler);
--      * every other function loses PUBLIC/anon and keeps authenticated if it
--        had it (explicit grant);
--      * postgres and service_role keep EXECUTE where they had it (some
--        functions are owned by supabase_admin, and postgres no longer
--        inherits that role outside migrate.sh).
--   2. changes the default privileges of the migration roles so a new
--      function starts with no EXECUTE for PUBLIC/anon/authenticated; each
--      migration grants what its function needs.
--
-- Postgres can only revoke the built-in PUBLIC grant globally (not per
-- schema), so that part is set for `postgres` (the migration runner in the
-- stack) only; `supabase_admin` also installs extensions, whose functions
-- must stay callable. The anon allowlist test catches a function created by
-- `supabase_admin` (CI runs the migrations as it) that forgets its revoke.

do $$
declare
    fn record;
    anon_allowed constant text[] := array[
        -- Public booking / waitlist / feedback / pass renewal / evidence.
        'public_availability', 'public_cancel_reservation',
        'public_claim_waitlist', 'public_create_reservation',
        'public_feedback_session', 'public_join_waitlist',
        'public_leave_waitlist', 'public_lot_profile',
        'public_pass_renewal', 'public_reservation_lookup',
        'public_reservation_pricing', 'public_session_summary',
        'public_session_summary_by_token', 'public_submit_feedback',
        'public_waitlist_info', 'public_waitlist_lookup',
        -- Merchant portal and online payment status (token-gated).
        'merchant_portal', 'merchant_validate', 'payment_intent_status',
        -- RLS/Storage helpers: answer false/null for anon.
        'can_read_evidence', 'can_read_lot', 'can_read_lpr_snapshot',
        'current_app_role', 'current_app_user_id', 'current_lot_id',
        'is_admin', 'is_lot_admin', 'is_lot_member', 'lot_from_header'
    ];
    internal constant text[] := array[
        -- jobs.sh / notifications-cron.sh
        'purge_audit_log', 'purge_whatsapp_messages',
        'purge_stale_notifications', 'expire_reservations',
        'purge_client_error_reports', 'notify_expiring_reservations',
        'renew_monthly_passes', 'notify_expiring_monthly_passes',
        'notify_overstays', 'purge_expired_idempotency',
        -- called only from other SECURITY DEFINER RPCs (the capacity check
        -- also answers VehicleAlreadyInsideError for any lot's plate)
        'replay_idempotent', 'remember_idempotent',
        'reservation_capacity_check', 'spot_target_capacity'
    ];
    had_anon boolean;
    had_auth boolean;
    had_service boolean;
    had_postgres boolean;
begin
    for fn in
        select p.oid,
               p.oid::regprocedure::text as signature,
               p.proname,
               p.prorettype = 'trigger'::regtype as is_trigger
          from pg_proc p
         where p.pronamespace = 'public'::regnamespace
           and p.prosecdef
           and p.prokind = 'f'
    loop
        had_anon := has_function_privilege('anon', fn.oid, 'execute');
        had_auth := has_function_privilege('authenticated', fn.oid, 'execute');
        had_service := has_function_privilege('service_role', fn.oid, 'execute');
        had_postgres := has_function_privilege('postgres', fn.oid, 'execute');

        execute format('revoke execute on function %s from public, anon', fn.signature);

        if fn.proname = any (internal) or fn.is_trigger then
            execute format('revoke execute on function %s from authenticated', fn.signature);
        elsif had_auth then
            execute format('grant execute on function %s to authenticated', fn.signature);
        end if;
        if fn.proname = any (anon_allowed) and had_anon then
            execute format('grant execute on function %s to anon', fn.signature);
        end if;
        if had_service or fn.proname = any (internal) then
            execute format('grant execute on function %s to service_role', fn.signature);
        end if;
        if had_postgres or fn.proname = any (internal) then
            execute format('grant execute on function %s to postgres', fn.signature);
        end if;
    end loop;
end $$;

-- New functions start closed.
alter default privileges for role postgres
    revoke execute on functions from public;
alter default privileges for role postgres in schema public
    revoke execute on functions from anon, authenticated;
-- Supabase Cloud (supabase/apply-cloud.sh) runs migrations as postgres,
-- which is not a member of supabase_admin there.
do $$
begin
    if pg_has_role(current_user, 'supabase_admin', 'MEMBER') then
        alter default privileges for role supabase_admin in schema public
            revoke execute on functions from anon, authenticated;
    end if;
end $$;
