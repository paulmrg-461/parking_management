-- What the offline queue relies on to replay a delete in its lot
-- (deleteVersioned in lib/core/network/versioned_write.dart): a delete that
-- matches no row is followed by a read with the same x-lot-id.
--   * the user lost the lot and the row exists: one of the two raises;
--   * the user may only read the row: the read returns it;
--   * the row is gone, or lives in another lot: nothing, and no hint of which.
-- Runs in one transaction and rolls back; no fixture survives.
begin;

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-000000019100', 'qe_owner@parking.local',
     '{"role": "admin", "platform_admin": true}'),
    ('00000000-0000-0000-0000-000000019101', 'qe_admin@parking.local', '{"role": "admin"}');
insert into public.parking_lots (code, name) values ('QEA', 'Queue A'), ('QEB', 'Queue B');
select set_config('qe.a', (select id::text from public.parking_lots where code = 'QEA'), true),
       set_config('qe.b', (select id::text from public.parking_lots where code = 'QEB'), true);
delete from public.lot_members
 where user_id = (select id from public.users where username = 'qe_admin');
insert into public.lot_members (user_id, lot_id, role)
select u.id, l.id, 'admin' from public.users u, public.parking_lots l
 where u.username = 'qe_admin' and l.code in ('QEA', 'QEB');
insert into public.categories (name, lot_id)
select 'qe ' || n, current_setting('qe.b')::integer from generate_series(1, 3) n;
insert into public.tariffs (category_id, lot_id, type, amount)
select id, lot_id, 'hourly', 1000 from public.categories where name = 'qe 1';
select set_config('qe.category', (select id::text from public.categories where name = 'qe 2'), true),
       set_config('qe.tariff', (select t.id::text from public.tariffs t
                                  join public.categories c on c.id = t.category_id
                                 where c.name = 'qe 1'), true);

-- The two requests of the app: 'raised', 'deleted', 'visible' or 'nothing'.
create function pg_temp.replay_delete(p_table text, p_id integer, p_lot integer) returns text
language plpgsql as $$
declare
    touched integer;
begin
    perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000019101', true),
            set_config('request.headers', jsonb_build_object('x-lot-id', p_lot)::text, true);
    begin
        execute format('with gone as (delete from public.%I where id = $1 returning *)
                        select count(*) from gone', p_table) into touched using p_id;
        if touched > 0 then return 'deleted'; end if;
        execute format('select count(*) from public.%I where id = $1', p_table)
           into touched using p_id;
        return case when touched > 0 then 'visible' else 'nothing' end;
    exception when others then
        if sqlerrm <> 'LotRequiredError' then raise; end if;
        return 'raised';
    end;
end;
$$;

create function pg_temp.expect(p_case text, p_table text, p_id integer, p_lot integer, p_answer text)
returns void language plpgsql as $$
declare
    answer text := pg_temp.replay_delete(p_table, p_id, p_lot);
begin
    if answer <> p_answer then
        raise exception 'queued delete (%, %): % instead of %', p_case, p_table, answer, p_answer;
    end if;
end;
$$;

-- Security: from another lot, a row that exists and an id that never did look
-- the same, so the app cannot tell and must not call it done.
set local role authenticated;
select pg_temp.expect('other lot', 'categories', current_setting('qe.category')::integer,
                      current_setting('qe.a')::integer, 'nothing'),
       pg_temp.expect('unknown id', 'categories', 2000000000,
                      current_setting('qe.a')::integer, 'nothing'),
       pg_temp.expect('gone', 'categories', 2000000000,
                      current_setting('qe.b')::integer, 'nothing');
reset role;

-- Failure: demoted to operator, the row is still there to be read.
update public.lot_members set role = 'operator'
 where user_id = (select id from public.users where username = 'qe_admin')
   and lot_id = current_setting('qe.b')::integer;
set local role authenticated;
select pg_temp.expect('operator', 'categories', current_setting('qe.category')::integer,
                      current_setting('qe.b')::integer, 'visible'),
       pg_temp.expect('operator', 'tariffs', current_setting('qe.tariff')::integer,
                      current_setting('qe.b')::integer, 'visible');
reset role;

-- Security: out of the lot, the row raises instead of looking gone. With an
-- index scan and with a sequential one: the plan must not change the answer.
delete from public.lot_members
 where user_id = (select id from public.users where username = 'qe_admin')
   and lot_id = current_setting('qe.b')::integer;
set local role authenticated;
select pg_temp.expect('lost lot', 'categories', current_setting('qe.category')::integer,
                      current_setting('qe.b')::integer, 'raised'),
       pg_temp.expect('lost lot', 'tariffs', current_setting('qe.tariff')::integer,
                      current_setting('qe.b')::integer, 'raised');
set local enable_seqscan = off;
select pg_temp.expect('lost lot, index', 'categories', current_setting('qe.category')::integer,
                      current_setting('qe.b')::integer, 'raised'),
       pg_temp.expect('lost lot, index', 'tariffs', current_setting('qe.tariff')::integer,
                      current_setting('qe.b')::integer, 'raised');
reset enable_seqscan;
reset role;

-- Success: back in the lot as admin, the delete works.
insert into public.lot_members (user_id, lot_id, role)
select id, current_setting('qe.b')::integer, 'admin' from public.users where username = 'qe_admin';
set local role authenticated;
select pg_temp.expect('admin', 'categories', current_setting('qe.category')::integer,
                      current_setting('qe.b')::integer, 'deleted');
reset role;

rollback;
