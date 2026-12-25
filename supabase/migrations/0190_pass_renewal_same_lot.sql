-- Security: a pass can only renew a pass of its own lot.
--
-- `renewed_from_id` is unique and the client may write it, but nothing compared
-- the lots. An admin of lot B could point a pass of its own at a pass of lot A:
-- `renew_monthly_passes` then took that pass as already renewed, and lot A lost
-- the renewal without a notice.
--
-- A trigger and not the policy: the check reads monthly_passes itself (a policy
-- would recurse), it must also hold for definer writers, and it answers a pass
-- of another lot and an id that does not exist alike, before the unique index
-- and the foreign key can tell them apart.
--
-- Lock: SHARE ROW EXCLUSIVE on monthly_passes until the commit (writes wait,
-- reads do not). Existing rows are only counted: breaking a wrong link would
-- let the renewal job charge an old pass, which is a decision for a person.

create or replace function public.guard_pass_renewal_lot()
returns trigger
language plpgsql
set search_path = public
as $$
begin
    if new.renewed_from_id is not null and not exists (
        select 1 from public.monthly_passes parent
         where parent.id = new.renewed_from_id
           and parent.lot_id = new.lot_id
    ) then
        raise exception 'PassNotFoundError';
    end if;
    return new;
end;
$$;

revoke all on function public.guard_pass_renewal_lot() from public, anon, authenticated;

drop trigger if exists trg_guard_pass_renewal_lot on public.monthly_passes;
create trigger trg_guard_pass_renewal_lot
    before insert or update of renewed_from_id, lot_id on public.monthly_passes
    for each row execute function public.guard_pass_renewal_lot();

do $$
declare
    wrong integer;
begin
    select count(*) into wrong
      from public.monthly_passes child
      join public.monthly_passes parent on parent.id = child.renewed_from_id
     where parent.lot_id <> child.lot_id;
    raise notice 'passes that renew a pass of another lot: %', wrong;
end $$;
