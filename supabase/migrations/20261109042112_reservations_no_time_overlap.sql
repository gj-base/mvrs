-- Enforce the existing center-wide, non-rejected booking occupancy rule.
-- The user explicitly retained bookings 690 and 691 at 2026-11-12 10:00-11:00.
-- Two exclusion constraints allow ONLY that existing pair to overlap:
-- each booking still blocks every other booking through the other constraint.
-- Moving either booking or changing its duration removes its exception.
-- Half-open ranges allow adjacent bookings; legacy JSON durations match the API.
SET lock_timeout = '5s';
ALTER TABLE public.reservations
  ADD CONSTRAINT reservations_time_hhmm_check
  CHECK (reservation_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');

ALTER TABLE public.reservations
  ADD CONSTRAINT reservations_no_time_overlap_primary
  EXCLUDE USING gist ((tsrange(
      reservation_date + make_interval(mins => split_part(reservation_time, ':', 1)::integer * 60 + split_part(reservation_time, ':', 2)::integer),
      reservation_date + make_interval(mins => split_part(reservation_time, ':', 1)::integer * 60 + split_part(reservation_time, ':', 2)::integer
        + CASE WHEN reservation_duration_minutes = 60 OR person_info->>'reservation_duration_minutes' = '60' THEN 60 ELSE 30 END),
      '[)'
    )) WITH &&)
  WHERE (
    status IS DISTINCT FROM '반려'
    AND NOT (
      id = 691
      AND reservation_date = DATE '2026-11-12'
      AND reservation_time = '10:00'
      AND (reservation_duration_minutes = 60 OR person_info->>'reservation_duration_minutes' = '60') IS TRUE
    )
  );

ALTER TABLE public.reservations
  ADD CONSTRAINT reservations_no_time_overlap_legacy_guard
  EXCLUDE USING gist ((tsrange(
      reservation_date + make_interval(mins => split_part(reservation_time, ':', 1)::integer * 60 + split_part(reservation_time, ':', 2)::integer),
      reservation_date + make_interval(mins => split_part(reservation_time, ':', 1)::integer * 60 + split_part(reservation_time, ':', 2)::integer
        + CASE WHEN reservation_duration_minutes = 60 OR person_info->>'reservation_duration_minutes' = '60' THEN 60 ELSE 30 END),
      '[)'
    )) WITH &&)
  WHERE (
    status IS DISTINCT FROM '반려'
    AND NOT (
      id = 690
      AND reservation_date = DATE '2026-11-12'
      AND reservation_time = '10:00'
      AND (reservation_duration_minutes = 60 OR person_info->>'reservation_duration_minutes' = '60') IS TRUE
    )
  );
