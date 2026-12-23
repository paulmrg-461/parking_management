-- A low rating alerts the admins of the lot.
--
-- The survey (0111) stored the answer and nobody heard about it until an admin
-- opened the report. "Low" is 1 to 3 stars, the same cut `feedback_summary`
-- reports as `low_count`. Recipients follow 0155: active `lot_members` admins
-- of the lot. The unique `session_id` already allows one answer per visit; the
-- dedupe key keeps one alert per answer and admin.

create or replace function public.trg_session_feedback_low_alert()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    visited_plate text;
begin
    select v.plate into visited_plate
      from public.parking_sessions s
      join public.vehicles v on v.id = s.vehicle_id
     where s.id = new.session_id;

    insert into public.notifications (
        user_id, type, title, body, data, dedupe_key, lot_id
    )
    select u.id,
           'feedback_low',
           'Calificación baja: ' || new.rating || ' de 5',
           'Vehículo ' || coalesce(visited_plate, '') || case
               when new.comment = '' then ''
               else ': ' || left(new.comment, 140)
           end,
           jsonb_build_object(
               'feedback_id', new.id,
               'session_id', new.session_id,
               'plate', visited_plate,
               'rating', new.rating
           ),
           'feedback_low:' || new.id || ':user:' || u.id,
           new.lot_id
      from public.users u
      join public.lot_members lm on lm.user_id = u.id
     where lm.lot_id = new.lot_id
       and lm.role = 'admin'
       and u.is_active
    on conflict (dedupe_key) do nothing;
    return null;
end;
$$;

revoke all on function public.trg_session_feedback_low_alert()
    from public, anon, authenticated;

drop trigger if exists trg_session_feedback_low_alert on public.session_feedback;
create trigger trg_session_feedback_low_alert
    after insert on public.session_feedback
    for each row
    when (new.rating <= 3)
    execute function public.trg_session_feedback_low_alert();
