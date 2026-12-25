-- The last admin of a lot in `admin-users`, and the waitlist turn of a car that
-- enters.
--
-- * `admin-users` deactivated, deleted or demoted the only admin of a lot: it
--   only looked at the whole installation, and with separate reads, so two
--   requests at once both passed. `admin_update_user` applies the rule of
--   `set_lot_member` (`LastAdminError`) and writes the change in the same
--   transaction. The way out is the same: give the lot another active admin.
-- * A turn stayed `waiting` after its car entered on its own. While the car was
--   inside it was passed over, but its own check-out freed a place and offered
--   it to the customer who had just left: a WhatsApp and a place held for
--   nobody. An offered turn stayed `offered` until the next run of the job.
--   A trigger now closes the turn at the check-in: `offered` becomes `claimed`
--   (as the job does), `waiting` becomes `left`: there was no offer, and the
--   report divides claimed by offered.
--
-- Lock order of 0196 (group, turns, holds): `check_in` already has the holds of
-- the plate when the trigger runs, so the trigger never waits for a turn (skip
-- locked). What it skips, and the turns that were already open, are closed by
-- `waitlist_expire_group` in the documented order.
-- `admin_update_user`: advisory `admin_users`, the admin rows of the lots
-- (ordered; the ones `set_lot_member` locks), then the user.
--
-- Data: nothing is changed; the job closes the old turns in its next run.
-- Locks: CREATE TRIGGER takes SHARE ROW EXCLUSIVE on `parking_sessions` for an
-- instant (it waits for open check-ins, no scan). Bodies: 0196, same
-- signatures and grants.

create or replace function public.admin_update_user(
    p_user_id integer,
    p_role text,
    p_is_active boolean,
    p_display_name text,
    p_lot_id integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    target public.users%rowtype;
    previous jsonb;
    lot_role text;
    lots integer[];
    deactivating boolean := p_is_active is not distinct from false;
    demoting boolean := p_role is not null and p_role <> 'admin';
begin
    if p_role is not null and p_role not in ('admin', 'operator') then
        raise exception 'InvalidRoleError';
    end if;
    perform pg_advisory_xact_lock(hashtext('admin_users'));
    select * into target from public.users u where u.id = p_user_id;
    if not found then
        raise exception 'UserNotFoundError';
    end if;
    if p_lot_id is not null
       and not exists (select 1 from public.parking_lots l where l.id = p_lot_id) then
        raise exception 'LotNotFoundError';
    end if;
    lot_role := coalesce(p_role, case when target.role = 'admin' then 'admin' else 'operator' end);

    -- The lots that lose this admin.
    select coalesce(array_agg(lm.lot_id), '{}') into lots
      from public.lot_members lm
     where lm.user_id = p_user_id
       and lm.role = 'admin'
       and (deactivating or demoting
            or (lm.lot_id = p_lot_id and lot_role <> 'admin'));

    if target.is_active then
        perform 1 from public.lot_members lm
          where lm.lot_id = any (lots) and lm.role = 'admin'
          order by lm.lot_id, lm.user_id
            for update;
        if exists (
            select 1 from unnest(lots) lost(lot_id)
             where not exists (
                select 1 from public.lot_members lm
                  join public.users u on u.id = lm.user_id and u.is_active
                 where lm.lot_id = lost.lot_id
                   and lm.role = 'admin'
                   and lm.user_id <> p_user_id
             )
        ) then
            raise exception 'LastAdminError';
        end if;
        if target.role = 'admin' and (deactivating or demoting) and not exists (
            select 1 from public.users u
             where u.role = 'admin' and u.is_active and u.id <> p_user_id
        ) then
            raise exception 'LastAdminError';
        end if;
        -- A role change never removes the platform flag.
        if target.is_platform_admin and deactivating and not exists (
            select 1 from public.users u
             where u.is_platform_admin and u.is_active and u.id <> p_user_id
        ) then
            raise exception 'LastAdminError';
        end if;
    end if;

    -- The state of before: `admin-users` puts it back if GoTrue refuses.
    select jsonb_build_object(
               'role', target.role,
               'is_active', target.is_active,
               'display_name', target.display_name,
               'members', coalesce(jsonb_agg(jsonb_build_object(
                   'user_id', lm.user_id, 'lot_id', lm.lot_id, 'role', lm.role
               )), '[]'::jsonb)
           )
      into previous
      from public.lot_members lm
     where lm.user_id = p_user_id;

    if p_role is not null then
        update public.lot_members set role = p_role where user_id = p_user_id;
    end if;
    if p_lot_id is not null then
        insert into public.lot_members (user_id, lot_id, role)
        values (p_user_id, p_lot_id, lot_role)
        on conflict (user_id, lot_id) do update set role = excluded.role;
    end if;
    update public.users
       set role = coalesce(p_role, role),
           is_active = coalesce(p_is_active, is_active),
           display_name = coalesce(p_display_name, display_name),
           updated_at = now()
     where id = p_user_id;
    return previous;
end;
$$;

revoke all on function public.admin_update_user(integer, text, boolean, text, integer)
    from public, anon, authenticated;
grant execute on function public.admin_update_user(integer, text, boolean, text, integer)
    to service_role;

-- ---------------------------------------------------------------------------
-- Waitlist
-- ---------------------------------------------------------------------------
create or replace function public.trg_waitlist_session_opened()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    update public.reservation_waitlist w
       set status = case when w.status = 'offered' then 'claimed' else 'left' end,
           claimed_at = case when w.status = 'offered' then now() end
     where w.id in (
        select t.id
          from public.reservation_waitlist t
          join public.vehicles v on v.plate = t.plate
         where v.id = new.vehicle_id
           and t.lot_id = new.lot_id
           and t.status in ('waiting', 'offered')
           for update of t skip locked
     );
    return new;
end;
$$;

revoke all on function public.trg_waitlist_session_opened() from public, anon, authenticated;

create or replace trigger trg_waitlist_session_opened
    after insert on public.parking_sessions
    for each row when (new.status = 'open')
    execute function public.trg_waitlist_session_opened();

create or replace function public.waitlist_car_inside(p_lot integer, p_plate text)
returns boolean
language sql
stable
set search_path = public
as $$
    select exists (
        select 1 from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id
         where v.plate = p_plate and s.lot_id = p_lot and s.status = 'open'
    );
$$;

revoke all on function public.waitlist_car_inside(integer, text)
    from public, anon, authenticated;
grant execute on function public.waitlist_car_inside(integer, text) to service_role;

create or replace function public.waitlist_expire_group(p_lot integer, p_group text)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    changed integer := 0;
    step integer := 0;
begin
    -- Order: group (as check_in), waitlist rows (as a claim), holds.
    perform pg_advisory_xact_lock(hashtext('group:' || p_lot || ':' || p_group));
    perform 1 from public.reservation_waitlist w
      where w.lot_id = p_lot and w.group_name = p_group and w.status = 'offered'
      order by w.id
        for update;

    -- The car is inside and its check-in could not close the turn (0202).
    update public.reservation_waitlist w
       set status = 'left'
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'waiting'
       and public.waitlist_car_inside(w.lot_id, w.plate);
    get diagnostics step = row_count;
    changed := changed + step;
    update public.category_reservations r
       set status = 'used'
      from public.reservation_waitlist w
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'offered'
       and w.reservation_id = r.id
       and r.status = 'active'
       and public.waitlist_car_inside(w.lot_id, w.plate);

    -- A check-in consumed the hold: the customer arrived, the turn is served.
    update public.reservation_waitlist w
       set status = 'claimed',
           claimed_at = coalesce(w.claimed_at, now())
      from public.category_reservations r
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'offered'
       and w.reservation_id = r.id
       and r.status = 'used';
    get diagnostics step = row_count;
    changed := changed + step;

    -- The hold is gone (cancelled/expired by someone else): the offer is over.
    update public.reservation_waitlist w
       set status = 'expired'
      from public.category_reservations r
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'offered'
       and w.reservation_id = r.id
       and r.status in ('cancelled', 'expired');
    get diagnostics step = row_count;
    changed := changed + step;

    -- The offer ran out: free the space explicitly (status-based exclusion, so
    -- the grace window does not starve the queue) and close the turn.
    update public.category_reservations r
       set status = 'expired'
      from public.reservation_waitlist w
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'offered'
       and w.reservation_id = r.id
       and r.status = 'active'
       and w.offer_until <= now();
    get diagnostics step = row_count;
    changed := changed + step;

    update public.reservation_waitlist w
       set status = 'expired'
     where w.lot_id = p_lot and w.group_name = p_group
       and ((w.status = 'offered' and w.offer_until <= now())
            or (w.status = 'waiting' and w.wait_until <= now()));
    get diagnostics step = row_count;
    return changed + step;
end;
$$;

revoke all on function public.waitlist_expire_group(integer, text)
    from public, anon, authenticated;
grant execute on function public.waitlist_expire_group(integer, text) to service_role;

create or replace function public.waitlist_expire()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    item record;
    changed integer := 0;
begin
    -- The scheduler and the host cron may overlap: one run is enough.
    if not pg_try_advisory_xact_lock(hashtext('waitlist_jobs')) then
        return 0;
    end if;
    for item in
        select distinct w.lot_id, w.group_name
          from public.reservation_waitlist w
         where w.status = 'offered'
            or (w.status = 'waiting'
                and (w.wait_until <= now()
                     or public.waitlist_car_inside(w.lot_id, w.plate)))
         order by 1, 2
    loop
        begin
            changed := changed
                + public.waitlist_expire_group(item.lot_id, item.group_name);
        exception when others then
            raise warning 'waitlist_expire: lot % group %: %',
                item.lot_id, item.group_name, sqlerrm;
        end;
    end loop;
    perform public.waitlist_dispatch_all();
    return changed;
end;
$$;

revoke all on function public.waitlist_expire() from public, anon, authenticated;
grant execute on function public.waitlist_expire() to service_role;
