BEGIN;
CREATE TEMP TABLE reservation_overlap_test (LIKE public.reservations INCLUDING DEFAULTS);
-- Enforce the existing center-wide, non-rejected booking occupancy rule.
-- The user explicitly retained bookings 690 and 691 at 2026-11-12 10:00-11:00.
-- Two exclusion constraints allow ONLY that existing pair to overlap:
-- each booking still blocks every other booking through the other constraint.
-- Moving either booking or changing its duration removes its exception.
-- Half-open ranges allow adjacent bookings; legacy JSON durations match the API.
SET lock_timeout = '5s';
ALTER TABLE pg_temp.reservation_overlap_test
  ADD CONSTRAINT reservations_time_hhmm_check
  CHECK (reservation_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');

ALTER TABLE pg_temp.reservation_overlap_test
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

ALTER TABLE pg_temp.reservation_overlap_test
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

INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status,reservation_duration_minutes)
VALUES (690,'2026-11-12','10:00','TEST','승인',60),(691,'2026-11-12','10:00','TEST','승인',60);
DO $test$
BEGIN
  BEGIN
    INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status) VALUES (-1,'2026-11-12','10:00','TEST','승인');
    RAISE EXCEPTION 'FAIL: third reservation accepted';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  BEGIN
    INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status) VALUES (-2,'2026-11-12','10:30','TEST','승인');
    RAISE EXCEPTION 'FAIL: partial overlap accepted';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status) VALUES (-3,'2026-11-12','11:00','TEST','승인');
  INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status) VALUES (-4,'2026-11-12','10:00','TEST','반려');
  BEGIN
    UPDATE reservation_overlap_test SET status='승인' WHERE id=-4;
    RAISE EXCEPTION 'FAIL: rejected reservation reactivated into occupied time';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  BEGIN
    UPDATE reservation_overlap_test SET reservation_time='10:30' WHERE id=-3;
    RAISE EXCEPTION 'FAIL: update to occupied time accepted';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  BEGIN
    UPDATE reservation_overlap_test SET reservation_time='10:30' WHERE id=691;
    RAISE EXCEPTION 'FAIL: legacy exception survived time change';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  DELETE FROM reservation_overlap_test WHERE id=690;
  BEGIN
    INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status) VALUES (-5,'2026-11-12','10:30','TEST','승인');
    RAISE EXCEPTION 'FAIL: remaining legacy booking not protected';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
  INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status,person_info) VALUES (-6,'2026-11-13','10:00','TEST','승인','{"reservation_duration_minutes":60}');
  BEGIN
    INSERT INTO reservation_overlap_test(id,reservation_date,reservation_time,car_number_1,status) VALUES (-7,'2026-11-13','10:30','TEST','승인');
    RAISE EXCEPTION 'FAIL: JSON duration ignored';
  EXCEPTION WHEN exclusion_violation THEN NULL; END;
END $test$;
SELECT 'PASS: legacy pair, third booking, partial overlap, adjacent booking, rejection, reactivation, update, legacy movement, remaining legacy protection, JSON duration' AS result;
ROLLBACK;
