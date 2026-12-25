-- The push queue without the notices nobody can receive, and a limit for the
-- error reports of the app.
--
-- * `push-dispatch` took the 50 oldest pending notices. One for a user without
--   a device failed three times and held a place each time, so a lot with many
--   such users delayed the notices that can be delivered. `take_push_batch`
--   returns only what a configured channel can deliver. The rest is closed
--   (`pushed_at`, without a failed attempt); it stays unread in the app.
-- * Rule: a device receives the notices created since it belongs to its user.
--   Registering a device later, or a shared phone that changes hands, sends
--   nothing old. There is no age limit for a device already registered.
-- * `report_client_error` stored every call. Now the same error (user,
--   platform, version, message and stack) within 24 hours is one row with a
--   count. Limits per 24 hours: 30 different errors per user, 500 for the
--   installation, where a user without reports still gets one. A refused report
--   is an answer (`stored` false), never an error. `context` had no size limit.
--
-- Old app and old functions keep working: same signatures and grants.
-- Data: nothing is changed by the migration; the first runs of `push-dispatch`
-- close old notices without a device, 1000 at a time.
-- Locks: two new columns take ACCESS EXCLUSIVE on `client_error_reports` for an
-- instant (constant default, no rewrite). Bodies: 0008, 0022, 0030 and 0154.

create or replace function public.take_push_batch(
    p_fcm boolean,
    p_web boolean,
    p_limit integer default 50
)
returns table (
    id bigint,
    user_id integer,
    title text,
    body text,
    data jsonb,
    push_attempts integer
)
language plpgsql
security definer
set search_path = public
as $$
#variable_conflict use_column
begin
    if not (coalesce(p_fcm, false) or coalesce(p_web, false)) then
        return;
    end if;

    update public.notifications n
       set pushed_at = now()
     where n.id in (
        select q.id
          from public.notifications q
         where q.pushed_at is null
           and q.push_attempts < 3
           and not public.has_push_device(q.user_id, q.created_at, p_fcm, p_web)
         order by q.created_at
         limit 1000
           for update skip locked
     );

    return query
    select q.id, q.user_id, q.title, q.body, q.data, q.push_attempts
      from public.notifications q
     where q.pushed_at is null
       and q.push_attempts < 3
       and public.has_push_device(q.user_id, q.created_at, p_fcm, p_web)
     order by q.created_at, q.id
     limit least(greatest(coalesce(p_limit, 50), 1), 200);
end;
$$;

create or replace function public.has_push_device(
    p_user_id integer,
    p_since timestamptz,
    p_fcm boolean,
    p_web boolean
)
returns boolean
language sql
stable
set search_path = public
as $$
    select (p_fcm and exists (
               select 1 from public.device_tokens d
                where d.user_id = p_user_id and d.created_at <= p_since))
        or (p_web and exists (
               select 1 from public.web_push_subscriptions w
                where w.user_id = p_user_id and w.created_at <= p_since));
$$;

revoke all on function public.has_push_device(integer, timestamptz, boolean, boolean)
    from public, anon, authenticated;
grant execute on function public.has_push_device(integer, timestamptz, boolean, boolean)
    to service_role;
revoke all on function public.take_push_batch(boolean, boolean, integer)
    from public, anon, authenticated;
grant execute on function public.take_push_batch(boolean, boolean, integer) to service_role;

-- `created_at` is the day the device came to its user.
create or replace function public.register_device_token(
    p_token text,
    p_platform text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
begin
    if p_token is null or length(btrim(p_token)) < 10 then
        raise exception 'InvalidDeviceToken';
    end if;
    if p_platform not in ('android', 'ios', 'web') then
        raise exception 'InvalidDevicePlatform';
    end if;
    insert into public.device_tokens as d (user_id, token, platform)
    values (uid, btrim(p_token), p_platform)
    on conflict (token) do update
        set user_id = excluded.user_id,
            platform = excluded.platform,
            created_at = case when d.user_id = excluded.user_id
                              then d.created_at else now() end,
            last_seen_at = now();
end;
$$;

revoke all on function public.register_device_token(text, text) from public, anon;
grant execute on function public.register_device_token(text, text)
    to authenticated, service_role;

create or replace function public.save_web_push_subscription(
    p_endpoint text,
    p_p256dh text,
    p_auth text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    saved public.web_push_subscriptions%rowtype;
begin
    if nullif(btrim(coalesce(p_endpoint, '')), '') is null
       or nullif(btrim(coalesce(p_p256dh, '')), '') is null
       or nullif(btrim(coalesce(p_auth, '')), '') is null then
        raise exception 'InvalidPushSubscriptionError';
    end if;

    insert into public.web_push_subscriptions as w (user_id, endpoint, p256dh, auth)
    values (actor, btrim(p_endpoint), btrim(p_p256dh), btrim(p_auth))
    on conflict (endpoint) do update
        set user_id = excluded.user_id,
            p256dh = excluded.p256dh,
            auth = excluded.auth,
            created_at = case when w.user_id = excluded.user_id
                              then w.created_at else now() end,
            updated_at = now()
    returning * into saved;

    return jsonb_build_object(
        'id', saved.id,
        'endpoint', saved.endpoint,
        'user_id', saved.user_id
    );
end;
$$;

revoke all on function public.save_web_push_subscription(text, text, text) from public, anon;
grant execute on function public.save_web_push_subscription(text, text, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Error reports of the app
-- ---------------------------------------------------------------------------
alter table public.client_error_reports
    add column if not exists repeats integer not null default 1,
    add column if not exists last_seen_at timestamptz;

create or replace function public.report_client_error(
    p_platform text,
    p_message text,
    p_stack text default null,
    p_context jsonb default '{}'::jsonb,
    p_app_version text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    day_ago timestamptz := now() - interval '24 hours';
    new_platform text := left(coalesce(nullif(btrim(p_platform), ''), 'unknown'), 20);
    new_message text := left(btrim(p_message), 2000);
    new_stack text := left(p_stack, 8000);
    new_context jsonb := coalesce(p_context, '{}'::jsonb);
    new_version text := left(p_app_version, 40);
    mine integer;
    stored public.client_error_reports%rowtype;
begin
    if nullif(btrim(coalesce(p_message, '')), '') is null then
        raise exception 'InvalidDataError';
    end if;
    if octet_length(new_context::text) > 4000 then
        new_context := jsonb_build_object('truncated', left(new_context::text, 1000));
    end if;

    -- The calls of one user go one by one, so the count below is exact.
    perform pg_advisory_xact_lock(hashtext('client_error_report'), actor);

    update public.client_error_reports r
       set repeats = r.repeats + 1,
           last_seen_at = now()
     where r.id = (
        select e.id from public.client_error_reports e
         where e.user_id = actor
           and e.created_at > day_ago
           and e.message = new_message
           and e.platform = new_platform
           and e.stack is not distinct from new_stack
           and e.app_version is not distinct from new_version
         order by e.id desc
         limit 1
     )
    returning * into stored;

    if not found then
        select count(*) into mine
          from public.client_error_reports r
         where r.user_id = actor and r.created_at > day_ago;
        if mine >= 30 or (mine > 0 and (
            select count(*) from public.client_error_reports r
             where r.created_at > day_ago
        ) >= 500) then
            return jsonb_build_object('id', null, 'created_at', null, 'stored', false);
        end if;
        insert into public.client_error_reports (
            user_id, platform, message, stack, context, app_version
        )
        values (actor, new_platform, new_message, new_stack, new_context, new_version)
        returning * into stored;
    end if;

    return jsonb_build_object(
        'id', stored.id, 'created_at', stored.created_at, 'stored', true
    );
end;
$$;

revoke all on function public.report_client_error(text, text, text, jsonb, text)
    from public, anon;
grant execute on function public.report_client_error(text, text, text, jsonb, text)
    to authenticated, service_role;

create or replace function public.list_client_error_reports(
    p_limit integer default 50,
    p_days integer default 7
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    result jsonb;
begin
    perform public.require_platform_admin();
    select coalesce(jsonb_agg(item order by item ->> 'created_at' desc), '[]'::jsonb)
      into result
      from (
        select jsonb_build_object(
                   'id', r.id,
                   'platform', r.platform,
                   'message', r.message,
                   'stack', r.stack,
                   'context', r.context,
                   'app_version', r.app_version,
                   'created_at', r.created_at,
                   'repeats', r.repeats,
                   'last_seen_at', coalesce(r.last_seen_at, r.created_at),
                   'actor', u.username
               ) as item
          from (
            select *
              from public.client_error_reports
             where created_at > now() - make_interval(days => greatest(coalesce(p_days, 1), 1))
             order by created_at desc
             limit greatest(coalesce(p_limit, 50), 1)
          ) r
          left join public.users u on u.id = r.user_id
      ) rows;
    return result;
end;
$$;

revoke all on function public.list_client_error_reports(integer, integer) from public, anon;
grant execute on function public.list_client_error_reports(integer, integer)
    to authenticated, service_role;
