-- BE-P0-04 (Issue #35), option X: acceptance SQL for the shift_slots BEFORE UPDATE guard.
-- (run AFTER 20261207110000_be_p0_04_shift_slots_update_guard.sql)
--
-- NOT EXECUTED. Written for review only. Running it needs the separate, explicit approval for
-- real-DB acceptance and a dedicated isolated database. All checks must be true.
-- One transaction, rolled back. ASCII only. Synthetic data only (example.invalid addresses, year 2099).
--
-- Case ids refer to the #35 acceptance table (C-xx).
-- Covered here (rules, one session):  C-06 (cancelled assignments are not counted), C-07 (unrelated update on
--   a row that already violates the capacity rule), C-10 (regression: valid edits still pass, also under RLS as a
--   Manager), plus the three guard rules R1 / R2 / R3 and the trigger definition / privileges.
-- NOT coverable in one session (needs two independent connections with a managed sync point, both orders):
--   C-01, C-02, C-03, C-04 (edit x writer races), C-05 (existing writer regression under load), C-08 (deadlock
--   check), C-09 (screen / audit / DB agreement). They need a separate concurrency runner and approval.
-- Known impact: scripts/integration/sql/p0-3-review-warning-fingerprint-test.sql case 7 updates ends_at of a
--   Shift that has applications; it is rejected by this guard and needs a PM decision (not changed here).

begin;

select 'guard: no cron schema (isolated DB)', (not exists (select 1 from pg_namespace where nspname = 'cron'))::text;
select 'guard: fixture ids unused', (not exists (select 1 from auth.users where id::text like 'b4000000-%') and not exists (select 1 from public.branches where code like 'B4-TEST-%'))::text;

-- Helper: run a statement and return 'sqlstate:message' or 'ok' (runs with the CURRENT role's privileges).
create function pg_temp.attempt(p_sql text) returns text
language plpgsql
as $$
begin
  execute p_sql;
  return 'ok';
exception when others then
  return sqlstate || ':' || sqlerrm;
end;
$$;

-- Synthetic principals and a branch.
insert into auth.users (id, aud, role, email) values
  ('b4000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'b4-manager@example.invalid');
insert into public.profiles (id, display_name, account_type, is_active) values
  ('b4000000-0000-0000-0000-000000000001', 'B4 manager', 'manager', true);
insert into public.branches (id, code, name) values
  ('b4b00000-0000-0000-0000-000000000001', 'B4-TEST-B1', 'B4 test branch 1');
insert into public.manager_branch_access (profile_id, branch_id, role) values
  ('b4000000-0000-0000-0000-000000000001', 'b4b00000-0000-0000-0000-000000000001', 'manager');
insert into public.workplaces (id, branch_id, name, address) values
  ('b4d00000-0000-0000-0000-000000000001', 'b4b00000-0000-0000-0000-000000000001', 'B4 test workplace', 'B4 test address');
insert into public.projects (id, branch_id, name, status, start_date, end_date) values
  ('b4e00000-0000-0000-0000-000000000001', 'b4b00000-0000-0000-0000-000000000001', 'B4 test project', 'recruiting', '2099-05-01', '2099-05-31');
insert into public.jobs (id, project_id, workplace_id, name) values
  ('b4f00000-0000-0000-0000-000000000001', 'b4e00000-0000-0000-0000-000000000001', 'b4d00000-0000-0000-0000-000000000001', 'B4 test job');
insert into public.workers (id, staff_code, branch_id, auth_profile_id, display_name, status)
select ('b4c00000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'B4-W' || n, 'b4b00000-0000-0000-0000-000000000001', null, 'B4 worker ' || n, 'active'
from generate_series(1, 10) as n;

-- Shifts (one per scenario, different days so no worker overlaps):
--  S1 capacity 5: 2 active (assigned, confirmed) + 1 cancelled_by_company      -> R1, C-06
--  S2 capacity 3: 1 assigned + 1 completed                                      -> R1 (completed counts)
--  S3 capacity 5: 1 active assignment + 1 application                           -> R2, R3 locked
--  S4 capacity 5: 1 application only                                            -> R2 locked, R3 open
--  S5 capacity 5: 1 cancelled assignment only, no application                   -> R2 open, R3 open
--  S6 capacity 5: no children                                                   -> all open, also under RLS
--  S7 capacity 1 but 2 active assignments (pre-existing violation, built below) -> C-07
insert into public.shift_slots (id, job_id, starts_at, ends_at, required_workers, status) values
  ('b4a00000-0000-0000-0000-000000000001', 'b4f00000-0000-0000-0000-000000000001', '2099-05-01 09:00+09', '2099-05-01 17:00+09', 5, 'recruiting'),
  ('b4a00000-0000-0000-0000-000000000002', 'b4f00000-0000-0000-0000-000000000001', '2099-05-02 09:00+09', '2099-05-02 17:00+09', 3, 'recruiting'),
  ('b4a00000-0000-0000-0000-000000000003', 'b4f00000-0000-0000-0000-000000000001', '2099-05-03 09:00+09', '2099-05-03 17:00+09', 5, 'recruiting'),
  ('b4a00000-0000-0000-0000-000000000004', 'b4f00000-0000-0000-0000-000000000001', '2099-05-04 09:00+09', '2099-05-04 17:00+09', 5, 'recruiting'),
  ('b4a00000-0000-0000-0000-000000000005', 'b4f00000-0000-0000-0000-000000000001', '2099-05-05 09:00+09', '2099-05-05 17:00+09', 5, 'recruiting'),
  ('b4a00000-0000-0000-0000-000000000006', 'b4f00000-0000-0000-0000-000000000001', '2099-05-06 09:00+09', '2099-05-06 17:00+09', 5, 'recruiting'),
  ('b4a00000-0000-0000-0000-000000000007', 'b4f00000-0000-0000-0000-000000000001', '2099-05-07 09:00+09', '2099-05-07 17:00+09', 5, 'recruiting');
insert into public.assignments (id, shift_slot_id, worker_id, source, status) values
  ('b4800000-0000-0000-0000-000000000011', 'b4a00000-0000-0000-0000-000000000001', 'b4c00000-0000-0000-0000-000000000001', 'manager', 'assigned'),
  ('b4800000-0000-0000-0000-000000000012', 'b4a00000-0000-0000-0000-000000000001', 'b4c00000-0000-0000-0000-000000000002', 'manager', 'confirmed'),
  ('b4800000-0000-0000-0000-000000000013', 'b4a00000-0000-0000-0000-000000000001', 'b4c00000-0000-0000-0000-000000000003', 'manager', 'cancelled_by_company'),
  ('b4800000-0000-0000-0000-000000000021', 'b4a00000-0000-0000-0000-000000000002', 'b4c00000-0000-0000-0000-000000000004', 'manager', 'assigned'),
  ('b4800000-0000-0000-0000-000000000022', 'b4a00000-0000-0000-0000-000000000002', 'b4c00000-0000-0000-0000-000000000005', 'manager', 'completed'),
  ('b4800000-0000-0000-0000-000000000031', 'b4a00000-0000-0000-0000-000000000003', 'b4c00000-0000-0000-0000-000000000006', 'manager', 'assigned'),
  ('b4800000-0000-0000-0000-000000000051', 'b4a00000-0000-0000-0000-000000000005', 'b4c00000-0000-0000-0000-000000000007', 'manager', 'cancelled_by_company'),
  ('b4800000-0000-0000-0000-000000000071', 'b4a00000-0000-0000-0000-000000000007', 'b4c00000-0000-0000-0000-000000000008', 'manager', 'assigned'),
  ('b4800000-0000-0000-0000-000000000072', 'b4a00000-0000-0000-0000-000000000007', 'b4c00000-0000-0000-0000-000000000009', 'manager', 'assigned');
insert into public.shift_applications (id, shift_slot_id, worker_id, status) values
  ('b4900000-0000-0000-0000-000000000031', 'b4a00000-0000-0000-0000-000000000003', 'b4c00000-0000-0000-0000-00000000000a', 'applied'),
  ('b4900000-0000-0000-0000-000000000041', 'b4a00000-0000-0000-0000-000000000004', 'b4c00000-0000-0000-0000-00000000000a', 'applied');
-- S7: build the pre-existing violation (capacity 1 < 2 active assignments) with triggers disabled for this one statement.
set local session_replication_role = replica;
update public.shift_slots set required_workers = 1 where id = 'b4a00000-0000-0000-0000-000000000007';
set local session_replication_role = origin;

-- Trigger definition and privileges.
select 'definition: BEFORE UPDATE ROW trigger on the four guarded columns only', (count(*) = 1 and bool_and((t.tgtype & 2) = 2 and (t.tgtype & 16) = 16 and (t.tgtype & 1) = 1) and bool_and(t.tgattr::int2[] @> array[(select a.attnum from pg_attribute a where a.attrelid = 'public.shift_slots'::regclass and a.attname = 'starts_at')]) and bool_and(array_length(t.tgattr::int2[], 1) = 4))::text
from pg_trigger as t where t.tgrelid = 'public.shift_slots'::regclass and t.tgname = 'guard_shift_slots_update' and not t.tgisinternal;
select 'definition: guard function is SECURITY DEFINER, empty search_path, owner postgres', (p.prosecdef and p.proconfig = array['search_path=""'] and pg_get_userbyid(p.proowner) = 'postgres')::text
from pg_proc as p where p.pronamespace = 'private'::regnamespace and p.proname = 'guard_shift_slots_update';
select 'privilege: guard function is not executable by API roles', (not has_function_privilege('authenticated', 'private.guard_shift_slots_update()', 'EXECUTE') and not has_function_privilege('anon', 'private.guard_shift_slots_update()', 'EXECUTE'))::text;

-- R1: capacity cannot go below the number of active (assigned / confirmed / completed) assignments.
select 'R1: capacity below active count is rejected (S1: 2 active)', (pg_temp.attempt($q$update public.shift_slots set required_workers = 1 where id = 'b4a00000-0000-0000-0000-000000000001'$q$) = '23514:shift_capacity_below_active_assignments')::text;
select 'R1: capacity unchanged after the rejection', ((select required_workers from public.shift_slots where id = 'b4a00000-0000-0000-0000-000000000001') = 5)::text;
select 'C-06: cancelled assignment is not counted (capacity 2 allowed with 2 active + 1 cancelled)', (pg_temp.attempt($q$update public.shift_slots set required_workers = 2 where id = 'b4a00000-0000-0000-0000-000000000001'$q$) = 'ok' and (select required_workers from public.shift_slots where id = 'b4a00000-0000-0000-0000-000000000001') = 2)::text;
select 'R1: completed assignment is counted (S2: capacity 1 rejected, 2 allowed)', (pg_temp.attempt($q$update public.shift_slots set required_workers = 1 where id = 'b4a00000-0000-0000-0000-000000000002'$q$) = '23514:shift_capacity_below_active_assignments' and pg_temp.attempt($q$update public.shift_slots set required_workers = 2 where id = 'b4a00000-0000-0000-0000-000000000002'$q$) = 'ok')::text;
select 'R1: raising capacity is always allowed', (pg_temp.attempt($q$update public.shift_slots set required_workers = 9 where id = 'b4a00000-0000-0000-0000-000000000001'$q$) = 'ok')::text;

-- R2: planned time cannot change when the Shift has any application or any active assignment.
select 'R2: time change rejected with an active assignment (S3)', (pg_temp.attempt($q$update public.shift_slots set starts_at = '2099-05-03 10:00+09' where id = 'b4a00000-0000-0000-0000-000000000003'$q$) = '23514:shift_time_locked_by_applications_or_assignments')::text;
select 'R2: ends_at change is guarded as well (S3)', (pg_temp.attempt($q$update public.shift_slots set ends_at = '2099-05-03 18:00+09' where id = 'b4a00000-0000-0000-0000-000000000003'$q$) = '23514:shift_time_locked_by_applications_or_assignments')::text;
select 'R2: time change rejected with an application only (S4)', (pg_temp.attempt($q$update public.shift_slots set starts_at = '2099-05-04 10:00+09' where id = 'b4a00000-0000-0000-0000-000000000004'$q$) = '23514:shift_time_locked_by_applications_or_assignments')::text;
select 'R2: time change allowed with only a cancelled assignment and no application (S5)', (pg_temp.attempt($q$update public.shift_slots set starts_at = '2099-05-05 10:00+09' where id = 'b4a00000-0000-0000-0000-000000000005'$q$) = 'ok')::text;
select 'R2: time change allowed with no children (S6)', (pg_temp.attempt($q$update public.shift_slots set starts_at = '2099-05-06 10:00+09' where id = 'b4a00000-0000-0000-0000-000000000006'$q$) = 'ok')::text;
select 'R2: rejected edits left the times unchanged (S3, S4)', ((select count(*) from public.shift_slots where id in ('b4a00000-0000-0000-0000-000000000003', 'b4a00000-0000-0000-0000-000000000004') and starts_at in ('2099-05-03 09:00+09', '2099-05-04 09:00+09') and ends_at in ('2099-05-03 17:00+09', '2099-05-04 17:00+09')) = 2)::text;

-- R3: break_minutes cannot change when the Shift has an active assignment.
select 'R3: break change rejected with an active assignment (S3)', (pg_temp.attempt($q$update public.shift_slots set break_minutes = 60 where id = 'b4a00000-0000-0000-0000-000000000003'$q$) = '23514:shift_break_locked_by_assignments')::text;
select 'R3: break change allowed with an application only (S4)', (pg_temp.attempt($q$update public.shift_slots set break_minutes = 60 where id = 'b4a00000-0000-0000-0000-000000000004'$q$) = 'ok')::text;
select 'R3: break change allowed with only a cancelled assignment (S5) and with no children (S6)', (pg_temp.attempt($q$update public.shift_slots set break_minutes = 45 where id = 'b4a00000-0000-0000-0000-000000000005'$q$) = 'ok' and pg_temp.attempt($q$update public.shift_slots set break_minutes = 45 where id = 'b4a00000-0000-0000-0000-000000000006'$q$) = 'ok')::text;

-- Columns outside the guard stay free, and a same-value write is not a change.
select 'unguarded columns stay editable with children present (S3: label, status)', (pg_temp.attempt($q$update public.shift_slots set label = 'B4 label', status = 'closed' where id = 'b4a00000-0000-0000-0000-000000000003'$q$) = 'ok')::text;
select 'same-value write on guarded columns is not a change (S3)', (pg_temp.attempt($q$update public.shift_slots set required_workers = required_workers, starts_at = starts_at, ends_at = ends_at, break_minutes = break_minutes where id = 'b4a00000-0000-0000-0000-000000000003'$q$) = 'ok')::text;

-- C-07: a row that already violates the capacity rule (S7: capacity 1, 2 active) stays editable in unrelated columns.
select 'C-07: pre-existing violation row confirmed (capacity 1 < 2 active)', ((select required_workers from public.shift_slots where id = 'b4a00000-0000-0000-0000-000000000007') = 1)::text;
select 'C-07: unrelated update on the violating row is not rejected', (pg_temp.attempt($q$update public.shift_slots set label = 'B4 label 7', status = 'closed' where id = 'b4a00000-0000-0000-0000-000000000007'$q$) = 'ok')::text;
select 'C-07: guarded-column change on the violating row is still checked', (pg_temp.attempt($q$update public.shift_slots set required_workers = 1, break_minutes = 30 where id = 'b4a00000-0000-0000-0000-000000000007'$q$) = '23514:shift_break_locked_by_assignments')::text;

-- C-10: the guard also works for an authenticated Manager through RLS (valid edit passes, locked edit is rejected by the guard).
set local role authenticated;
set local request.jwt.claims = '{"sub":"b4000000-0000-0000-0000-000000000001","role":"authenticated"}';
select 'C-10 RLS: Manager valid edit passes (S6 capacity 4)', (pg_temp.attempt($q$update public.shift_slots set required_workers = 4 where id = 'b4a00000-0000-0000-0000-000000000006'$q$) = 'ok')::text;
select 'C-10 RLS: Manager locked edit is rejected by the guard, not by a permission error (S4 time)', (pg_temp.attempt($q$update public.shift_slots set ends_at = '2099-05-04 18:00+09' where id = 'b4a00000-0000-0000-0000-000000000004'$q$) = '23514:shift_time_locked_by_applications_or_assignments')::text;
reset role;
select 'C-10 RLS: results persisted as expected (S6 capacity 4, S4 ends_at unchanged)', ((select required_workers from public.shift_slots where id = 'b4a00000-0000-0000-0000-000000000006') = 4 and (select ends_at from public.shift_slots where id = 'b4a00000-0000-0000-0000-000000000004') = '2099-05-04 17:00+09')::text;

rollback;
