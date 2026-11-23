-- All reservation detail and mutation paths now authorize requests on the server.
revoke all privileges on table public.reservations from public, anon, authenticated;
drop policy if exists "Allow anon select" on public.reservations;
drop policy if exists "Allow anon insert" on public.reservations;
drop policy if exists "Allow anon update status" on public.reservations;
drop policy if exists "Allow authenticated select reservations" on public.reservations;
drop policy if exists "Allow authenticated insert reservations" on public.reservations;
drop policy if exists "Allow authenticated update reservations status" on public.reservations;
