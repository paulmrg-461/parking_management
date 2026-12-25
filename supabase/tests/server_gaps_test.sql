-- Push queue and error report limits (0201), last admin of a lot and the
-- waitlist turn of a car that enters (0202); settings before login. Own
-- transaction and fixtures.
begin;

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-00000000e901', 'sg-owner@parking.local',
     '{"role": "admin", "platform_admin": "true"}'),
    ('00000000-0000-0000-0000-00000000e902', 'sg-admin@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-00000000e903', 'sg-admin2@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-00000000e904', 'sg-ana@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000e905', 'sg-beto@parking.local', '{"role": "operator"}');

create function pg_temp.uid(p_who text) returns integer language sql as $$
    select id from public.users where username = 'sg-' || p_who
$$;
create function pg_temp.lot(p_code text default 'SG1') returns integer language sql as $$
    select id from public.parking_lots where code = p_code
$$;
create function pg_temp.act(p_who text, p_lot text default 'SG1') returns void
language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub',
        (select auth_user_id::text from public.users where username = 'sg-' || p_who), true);
    perform set_config('request.headers',
        jsonb_build_object('x-lot-id', pg_temp.lot(p_lot))::text, true);
end $$;
create function pg_temp.eq(p_label text, p_actual anyelement, p_expected anyelement)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception 'gaps: %: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;
create function pg_temp.refuses(p_label text, p_sql text, p_error text)
returns void language plpgsql as $$
begin
    begin
        execute p_sql;
    exception when others then
        if sqlerrm not like '%' || p_error || '%' then raise; end if;
        return;
    end;
    raise exception 'gaps: %: % was not raised', p_label, p_error;
end $$;

insert into public.parking_lots (code, name) values ('SG1', 'Gaps 1'), ('SG2', 'Gaps 2');
insert into public.parking_settings (lot_id, name)
select id, name from public.parking_lots where code in ('SG1', 'SG2')
on conflict (lot_id) do nothing;
delete from public.lot_members where user_id in (
    select id from public.users where username like 'sg-%');
insert into public.lot_members (lot_id, user_id, role) values
    (pg_temp.lot('SG1'), pg_temp.uid('admin'), 'admin'),
    (pg_temp.lot('SG1'), pg_temp.uid('admin2'), 'admin'),
    (pg_temp.lot('SG1'), pg_temp.uid('ana'), 'operator'),
    (pg_temp.lot('SG2'), pg_temp.uid('admin2'), 'admin'),
    (pg_temp.lot('SG2'), pg_temp.uid('ana'), 'operator');

-- ---------------------------------------------------------------------------
-- 1. Push queue
-- ---------------------------------------------------------------------------
-- The figures of healthcheck.sh, read from the script itself.
\set dead_sql `sed -n 's/^dead_pushes=$(sql "\(.*\)" || true)$/\1/p' healthcheck.sh`
\set backlog_sql `sed -n 's/^ *backlog=$(sql "\(.*\)" || true)$/\1/p' healthcheck.sh`

update public.notifications set pushed_at = now() where pushed_at is null;
create function pg_temp.notice(p_who text, p_key text, p_age interval) returns void
language sql as $$
    insert into public.notifications (user_id, type, title, body, dedupe_key, created_at)
    values (pg_temp.uid(p_who), 'sg', p_key, 'x', 'sg:' || p_key, now() - p_age)
$$;
create function pg_temp.batch(p_fcm boolean default true, p_web boolean default true,
                              p_limit integer default 50)
returns text language sql as $$
    select coalesce(string_agg(q.title, ',' order by q.created_at, q.id), '')
      from public.take_push_batch(p_fcm, p_web, p_limit) t
      join public.notifications q on q.id = t.id
$$;

-- Sixty notices nobody can receive are older than the one that can be sent.
select pg_temp.notice('beto', 'beto' || n, interval '3 hours') from generate_series(1, 60) n;
select pg_temp.notice('ana', 'ana-late', interval '1 hour');
insert into public.device_tokens (user_id, token, platform, created_at)
values (pg_temp.uid('ana'), 'sg-token-ana-1', 'android', now() - interval '2 days');
select pg_temp.notice('admin', 'web', interval '50 minutes');
insert into public.web_push_subscriptions (user_id, endpoint, p256dh, auth, created_at)
values (pg_temp.uid('admin'), 'https://push.invalid/sg1', 'k', 'a', now() - interval '2 days');

select pg_temp.eq('only what can be sent takes a place, however late', pg_temp.batch(), 'ana-late,web');
select pg_temp.eq('the limit counts what can be sent', pg_temp.batch(p_limit => 1), 'ana-late');
select pg_temp.eq('without a device it is closed, not failed',
    (select count(*) from public.notifications
      where user_id = pg_temp.uid('beto') and type = 'sg'
        and pushed_at is not null and push_attempts = 0), 60::bigint);
select pg_temp.eq('and it stays unread in the app',
    (select count(*) from public.notifications
      where user_id = pg_temp.uid('beto') and type = 'sg' and read_at is null), 60::bigint);

-- Registering later: only what happens from then on.
select pg_temp.notice('beto', 'beto-old', interval '10 minutes');
select pg_temp.act('beto');
select public.register_device_token('sg-token-beto-1', 'android');
select pg_temp.notice('beto', 'beto-new', interval '0');
select pg_temp.eq('no flood after registering', pg_temp.batch(), 'ana-late,web,beto-new');

-- A shared phone changes hands: the notices of before stay in the app.
select pg_temp.notice('admin2', 'admin2-old', interval '20 minutes');
select pg_temp.act('admin2');
select public.register_device_token('sg-token-ana-1', 'android');
select public.save_web_push_subscription('https://push.invalid/sg1', 'k', 'a');
select pg_temp.eq('a device that changes hands brings no old notices',
    pg_temp.batch(), 'beto-new');
-- The same person opening the app again does not lose what is pending.
select pg_temp.act('beto');
update public.device_tokens set created_at = now() - interval '1 day'
 where token = 'sg-token-beto-1';
select public.register_device_token('sg-token-beto-1', 'android');
select pg_temp.eq('registering again keeps the date',
    (select created_at from public.device_tokens where token = 'sg-token-beto-1'),
    now() - interval '1 day');

-- A channel that is not configured is no device.
select pg_temp.notice('admin2', 'admin2-now', interval '0');
delete from public.device_tokens where token = 'sg-token-ana-1';
select pg_temp.eq('no channel, nothing to do', pg_temp.batch(false, false), '');
select pg_temp.eq('and nothing is closed', (select pushed_at is null
    from public.notifications where dedupe_key = 'sg:admin2-now'), true);
select pg_temp.eq('the browser needs web push', pg_temp.batch(true, false), 'beto-new');
select pg_temp.eq('closed for lack of a channel', (select pushed_at is not null
    from public.notifications where dedupe_key = 'sg:admin2-now'), true);

-- Figures: a real failure is seen, a user without a device is not.
update public.notifications set pushed_at = now() where pushed_at is null;
select pg_temp.eq('nothing dead', (:dead_sql), 0::bigint);
select pg_temp.notice('beto', 'dead', interval '20 minutes');
update public.notifications set push_attempts = 3 where dedupe_key = 'sg:dead';
select pg_temp.eq('three failures are reported', (:dead_sql), 1::bigint);
select pg_temp.eq('and take no place', pg_temp.batch(), '');
update public.notifications set created_at = now() - interval '3 days' where dedupe_key = 'sg:dead';
select pg_temp.eq('but not for ever', (:dead_sql), 0::bigint);
select pg_temp.notice('ana', 'nobody', interval '20 minutes');
select pg_temp.eq('a dispatcher that does not run shows', (:backlog_sql), 1::bigint);
select pg_temp.batch();
select pg_temp.eq('a user without a device is no backlog', (:backlog_sql), 0::bigint);

select pg_temp.eq('only the service takes the queue', (
    select string_agg(r, ',') from unnest(array['anon', 'authenticated', 'service_role']) r
     where has_function_privilege(r, 'public.take_push_batch(boolean, boolean, integer)', 'execute')),
    'service_role');

-- ---------------------------------------------------------------------------
-- 2. Client error reports
-- ---------------------------------------------------------------------------
delete from public.client_error_reports;
create function pg_temp.report(p_message text, p_stack text default 'at a')
returns jsonb language sql as $$
    select public.report_client_error('web', p_message, p_stack, '{"kind": "bloc"}', '1.0')
$$;
create function pg_temp.reports(p_who text) returns bigint language sql as $$
    select count(*) from public.client_error_reports where user_id = pg_temp.uid(p_who)
$$;

select pg_temp.act('ana');
select pg_temp.report('TypeError') from generate_series(1, 40);
select pg_temp.eq('a repeated error is one report', pg_temp.reports('ana'), 1::bigint);
select pg_temp.eq('that counts', (select repeats from public.client_error_reports
    where user_id = pg_temp.uid('ana')), 40);
select pg_temp.report('TypeError', 'at b');
select pg_temp.eq('another place is another report', pg_temp.reports('ana'), 2::bigint);
select pg_temp.report('flood ' || n) from generate_series(1, 100) n;
select pg_temp.eq('one user has a limit', pg_temp.reports('ana'), 30::bigint);
select pg_temp.eq('the refusal is an answer, not an error',
    pg_temp.report('one more') ->> 'stored', 'false');
select pg_temp.eq('the first ones are kept',
    (select count(*) from public.client_error_reports where message = 'TypeError'), 2::bigint);
select pg_temp.eq('a known error still counts', (pg_temp.report('TypeError') ->> 'stored')::boolean, true);
select pg_temp.act('beto');
select pg_temp.report('beto');
select pg_temp.eq('others are not affected', pg_temp.reports('beto'), 1::bigint);

-- The limit of the installation: a user without reports today still gets one.
insert into public.client_error_reports (platform, message)
select 'web', 'fill ' || n from generate_series(1, 500) n;
select pg_temp.report('beto 2');
select pg_temp.eq('the installation has a limit', pg_temp.reports('beto'), 1::bigint);
select pg_temp.act('admin');
select pg_temp.report('admin 1');
select pg_temp.report('admin 2');
select pg_temp.eq('but everybody is heard once', pg_temp.reports('admin'), 1::bigint);
update public.client_error_reports set created_at = now() - interval '25 hours';
select pg_temp.act('ana');
select pg_temp.report('TypeError');
select pg_temp.eq('a new day starts again', (select count(*) from public.client_error_reports
    where message = 'TypeError' and user_id = pg_temp.uid('ana')
      and created_at > now() - interval '1 day'), 1::bigint);

-- Every field has a size.
select public.report_client_error(repeat('p', 99), repeat('m', 9000), repeat('s', 90000),
    jsonb_build_object('big', repeat('c', 900000)), repeat('v', 99));
select pg_temp.eq('no field is unbounded', (select max(octet_length(r::text)) < 20000
    from public.client_error_reports r), true);
select pg_temp.eq('a small context is untouched', (select context from public.client_error_reports
    where message = 'beto'), '{"kind": "bloc"}'::jsonb);
select pg_temp.eq('anonymous cannot report', has_function_privilege('anon',
    'public.report_client_error(text, text, text, jsonb, text)', 'execute'), false);
select pg_temp.act('owner');
select pg_temp.eq('the platform admin sees the repeats',
    (select max((item ->> 'repeats')::integer)
       from jsonb_array_elements(public.list_client_error_reports(500, 7)) item), 41);

-- ---------------------------------------------------------------------------
-- 3. The last admin of a lot (admin-users)
-- ---------------------------------------------------------------------------
create function pg_temp.change(p_who text, p_role text default null, p_active boolean default null,
                               p_lot text default null) returns jsonb language sql as $$
    select public.admin_update_user(pg_temp.uid(p_who), p_role, p_active, null, pg_temp.lot(p_lot))
$$;
create function pg_temp.roles(p_who text) returns text language sql as $$
    select u.role || ' ' || u.is_active || ' ' || coalesce(string_agg(l.code || ':' || lm.role, ','
           order by l.code), '')
      from public.users u
      left join public.lot_members lm on lm.user_id = u.id
      left join public.parking_lots l on l.id = lm.lot_id
     where u.id = pg_temp.uid(p_who) group by u.id
$$;

select pg_temp.refuses('deactivate', $$select pg_temp.change('admin2', p_active => false)$$, 'LastAdminError');
select pg_temp.refuses('demote', $$select pg_temp.change('admin2', 'operator')$$, 'LastAdminError');
select pg_temp.refuses('demote in one lot', $$
    update public.users set role = 'operator' where id = pg_temp.uid('admin2');
    select pg_temp.change('admin2', p_lot => 'SG2')$$, 'LastAdminError');
select pg_temp.eq('nothing changed', pg_temp.roles('admin2'), 'admin true SG1:admin,SG2:admin');
select pg_temp.refuses('unknown user',
    'select public.admin_update_user(-1, null, false, null, null)', 'UserNotFoundError');
select pg_temp.refuses('unknown lot',
    $$select public.admin_update_user(pg_temp.uid('ana'), null, null, null, -1)$$, 'LotNotFoundError');
select pg_temp.refuses('unknown role', $$select pg_temp.change('ana', 'owner')$$, 'InvalidRoleError');

-- A deactivated admin does not count, the way out does.
select pg_temp.change('ana', 'admin', false);
select pg_temp.refuses('the other admin is off', $$select pg_temp.change('admin2', p_active => false)$$,
    'LastAdminError');
select pg_temp.eq('an inactive admin can always change', pg_temp.change('ana', 'operator') ->> 'role', 'admin');
select pg_temp.act('owner');
select public.set_lot_member(pg_temp.uid('admin'), pg_temp.lot('SG2'), 'admin');
select pg_temp.eq('the answer has the state of before', pg_temp.change('admin2', p_active => false)
    - 'display_name' - 'members', '{"role": "admin", "is_active": true}'::jsonb);
select pg_temp.eq('deactivated', pg_temp.roles('admin2'), 'admin false SG1:admin,SG2:admin');
select pg_temp.change('admin2', p_active => true);
select pg_temp.change('admin2', 'operator');
select pg_temp.eq('demoted everywhere', pg_temp.roles('admin2'), 'operator true SG1:operator,SG2:operator');
select pg_temp.change('beto', p_lot => 'SG2');
select pg_temp.eq('a new lot', pg_temp.roles('beto'), 'operator true SG2:operator');

-- The last platform admin, with another admin in every lot.
update public.users set is_platform_admin = false
 where is_platform_admin and id <> pg_temp.uid('owner');
select pg_temp.refuses('the last platform admin', $$select pg_temp.change('owner', p_active => false)$$,
    'LastAdminError');
select pg_temp.eq('only the service can call it', (
    select string_agg(r, ',') from unnest(array['anon', 'authenticated', 'service_role']) r
     where has_function_privilege(r,
        'public.admin_update_user(integer, text, boolean, text, integer)', 'execute')), 'service_role');

-- ---------------------------------------------------------------------------
-- 4. The waitlist turn of a car that enters
-- ---------------------------------------------------------------------------
update public.users set is_active = true, role = 'operator' where id = pg_temp.uid('ana');
insert into public.categories (name, lot_id)
select c, pg_temp.lot(l) from unnest(array['car', 'moto']) c, unnest(array['SG1', 'SG2']) l;
insert into public.tariffs (category_id, lot_id, type, amount)
select id, lot_id, 'hourly', 5000 from public.categories
 where lot_id in (pg_temp.lot('SG1'), pg_temp.lot('SG2'));
update public.parking_settings set waitlist_enabled = true, car_capacity = 2
 where lot_id = pg_temp.lot('SG1');
create function pg_temp.category(p_name text, p_lot text default 'SG1') returns integer language sql as $$
    select id from public.categories where name = p_name and lot_id = pg_temp.lot(p_lot)
$$;
create function pg_temp.wait(p_plate text, p_category text default 'car', p_lot text default 'SG1')
returns void language sql as $$
    insert into public.reservation_waitlist
        (lot_id, category_id, group_name, plate, customer_name, customer_phone, wait_until)
    values (pg_temp.lot(p_lot), pg_temp.category(p_category, p_lot), p_category, p_plate, 'Ana',
            '3001234567', now() + interval '2 hours')
$$;
create function pg_temp.turn(p_plate text, p_lot text default 'SG1') returns text language sql as $$
    select w.status || coalesce(' ' || r.status, '')
      from public.reservation_waitlist w
      left join public.category_reservations r on r.id = w.reservation_id
     where w.plate = p_plate and w.lot_id = pg_temp.lot(p_lot) order by w.id desc limit 1
$$;
create function pg_temp.enter(p_plate text, p_category text default 'car') returns integer language sql as $$
    select (public.check_in(p_plate, pg_temp.category(p_category),
        p_client_entry_time => now() - interval '90 minutes') ->> 'id')::integer
$$;

select pg_temp.act('ana');
-- A waiting car gets in by itself; when it leaves, nobody may offer it a place.
select pg_temp.wait('SGW001');
select pg_temp.wait('SGW001', 'car', 'SG2');
select pg_temp.wait('SGW009', 'moto');
select set_config('sg.stay', pg_temp.enter('SGW001')::text, true);
select pg_temp.eq('the waiting turn ends at the check-in', pg_temp.turn('SGW001'), 'left');
select pg_temp.eq('not in another lot', pg_temp.turn('SGW001', 'SG2'), 'waiting');
select pg_temp.eq('nor another plate', pg_temp.turn('SGW009'), 'waiting');
select public.check_out(current_setting('sg.stay')::integer);
select public.waitlist_dispatch_all();
select pg_temp.eq('no offer after it left', (select count(*) from public.category_reservations
    where plate = 'SGW001' and lot_id = pg_temp.lot('SG1')), 0::bigint);

-- An offered car arrives before it confirms.
select pg_temp.wait('SGW002');
select public.waitlist_dispatch_all();
select pg_temp.eq('offered', pg_temp.turn('SGW002'), 'offered active');
select pg_temp.enter('SGW002');
select pg_temp.eq('the offer is served at the check-in', pg_temp.turn('SGW002'), 'claimed used');

-- The turn of another group of vehicles: the hold was used too.
select pg_temp.wait('SGW003', 'moto');
select public.waitlist_dispatch_all();
select pg_temp.enter('SGW003', 'car');
select pg_temp.eq('another group', pg_temp.turn('SGW003'), 'claimed used');

-- What the check-in could not close, the job does. Also turns of before 0202.
update public.reservation_waitlist set status = 'waiting', claimed_at = null
 where plate = 'SGW002' and lot_id = pg_temp.lot('SG1');
update public.reservation_waitlist set status = 'offered', claimed_at = null
 where plate = 'SGW003' and lot_id = pg_temp.lot('SG1');
update public.category_reservations set status = 'active'
 where plate = 'SGW003' and lot_id = pg_temp.lot('SG1');
select public.waitlist_expire();
select pg_temp.eq('the job ends a waiting turn', split_part(pg_temp.turn('SGW002'), ' ', 1), 'left');
select pg_temp.eq('and frees the place of an offer', pg_temp.turn('SGW003'), 'claimed used');

-- ---------------------------------------------------------------------------
-- 5. Settings before login
-- ---------------------------------------------------------------------------
-- The policy for `anon` looks for the first lot in `parking_lots`, where `anon`
-- has no policy: no row comes out, also with the table grant that the Supabase
-- image gives by default. Restrict the columns before making it work.
grant select on public.parking_lots to anon;
set local role anon;
select set_config('sg.anon', (select count(*)::text from public.parking_settings), true);
reset role;
select pg_temp.eq('anonymous reads no settings', current_setting('sg.anon'), '0');

rollback;
