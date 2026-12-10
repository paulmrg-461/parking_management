-- Branding writes without the `x-lot-id` header.
--
-- Storage does not forward the `x-lot-id` header (only PostgREST does), so
-- `is_admin()` — which resolves the lot from that header — is false for a lot
-- admin when Storage evaluates a policy. The write policy on the `branding`
-- bucket therefore only let platform admins upload.
--
-- The object name already carries the lot (`logo_<id>`, `cover_<id>`, written
-- by `logoPathForLot`/`coverPathForLot`), so the policy can decide from the
-- name and `lot_members` alone, with no header: a lot admin may write their
-- own lot's logo and cover, a platform admin may write any. Reads are
-- unchanged (the bucket is public-read).

create or replace function public.can_manage_branding(p_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_platform_admin() or exists (
        select 1
          from public.lot_members lm
         where lm.user_id = public.current_app_user_id()
           and lm.role = 'admin'
           and p_name in ('logo_' || lm.lot_id, 'cover_' || lm.lot_id)
    )
$$;

revoke all on function public.can_manage_branding(text) from public, anon;
grant execute on function public.can_manage_branding(text) to authenticated;

drop policy if exists branding_objects_admin_write on storage.objects;
create policy branding_objects_admin_write on storage.objects
    for all to authenticated
    using (bucket_id = 'branding' and public.can_manage_branding(name))
    with check (bucket_id = 'branding' and public.can_manage_branding(name));
