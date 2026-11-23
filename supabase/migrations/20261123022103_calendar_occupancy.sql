-- Public calendar returns one row per occupied half-hour. Editing may omit only a member's own company reservation.
create function public.calendar_occupied_slots(p_dates date[], p_edit_id bigint default null)
returns table(reservation_date date, reservation_time text)
language sql stable security definer set search_path = ''
as $$
  with bookings as (
    select r.reservation_date as day,
      case when trim(r.reservation_time) ~ '^([01][0-9]|2[0-3]):[0-5][0-9]'
        then left(trim(r.reservation_time), 5)::time end as starts,
      case when r.reservation_duration_minutes = 60 or r.person_info ->> 'reservation_duration_minutes' = '60'
        then interval '60 minutes' else interval '30 minutes' end as duration
    from public.reservations r
    where cardinality(p_dates) between 1 and 31 and r.reservation_date = any(p_dates)
      and r.status <> '반려'
      and not (p_edit_id is not null and r.id = p_edit_id and exists (
        select 1 from public.user_company_memberships m
        where m.user_id = (select auth.uid()) and m.company_id = r.company_id
      ))
  )
  select distinct b.day, to_char(s.slot, 'HH24:MI')
  from bookings b cross join generate_series(timestamp '2000-01-01 09:00', timestamp '2000-01-01 15:30', interval '30 minutes') s(slot)
  where s.slot < date '2000-01-01' + b.starts + b.duration
    and s.slot + interval '30 minutes' > date '2000-01-01' + b.starts;
$$;
revoke all on function public.calendar_occupied_slots(date[], bigint) from public;
grant execute on function public.calendar_occupied_slots(date[], bigint) to anon, authenticated;
