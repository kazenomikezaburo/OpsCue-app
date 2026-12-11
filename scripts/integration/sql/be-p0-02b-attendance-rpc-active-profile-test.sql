-- BE-P0-02B (Issue #32), option 1: acceptance SQL for the attendance RPCs.
-- (run AFTER 20261207100000_be_p0_02b_attendance_rpc_active_worker_profile.sql)
--
-- NOT EXECUTED. Written for review only. Running it needs the separate, explicit approval for
-- real-DB acceptance and a dedicated isolated database. All checks must be true.
-- One transaction, rolled back. ASCII only. Synthetic data only (example.invalid addresses).
--
-- Case ids refer to the #32 acceptance table (B2-xx).
-- Covered here: B2-01, B2-02, B2-03, B2-04, B2-05, B2-07, B2-08, B2-10, B2-11 (known limit, option 1),
--               B2-12, B2-13 (known limit, option 1), B2-18.
-- NOT coverable in plain SQL (needs a real PostgREST JWT / Server Action, see the PR text):
--               B2-06 (old JWT after deactivation), B2-09 (error contract over HTTP),
--               B2-14 and B2-17 (Manager / System Admin / FE regressions), B2-15 (other Worker RPCs).
-- B2-16 (constraint for workers.auth_profile_id) is not part of option 1.

begin;

select 'guard: no cron schema (isolated DB)', (not exists (select 1 from pg_namespace where nspname = 'cron'))::text;
select 'guard: fixture ids unused', (not exists (select 1 from auth.users where id::text like 'b2000000-%') and not exists (select 1 from public.branches where code like 'B2-TEST-%'))::text;

-- Helper: run a statement and return 'ok' or the error message (runs with the CURRENT role's privileges).
create function pg_temp.attempt(p_sql text) returns text
language plpgsql
as $$
begin
  execute p_sql;
  return 'ok';
exception when others then
  return sqlerrm;
end;
$$;

-- Synthetic principals.
--  WA valid Worker | WI profile inactive | WS Worker status inactive | WM manager profile linked to a Worker row
--  MG Manager (no Worker row) | WB another valid Worker (owner of the "other" assignment)
insert into auth.users (id, aud, role, email) values
  ('b2000000-0000-0000-0000-00000000000a', 'authenticated', 'authenticated', 'b2-wa@example.invalid'),
  ('b2000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'b2-wi@example.invalid'),
  ('b2000000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'b2-ws@example.invalid'),
  ('b2000000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'b2-wm@example.invalid'),
  ('b2000000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'b2-mg@example.invalid');
insert into public.profiles (id, display_name, account_type, is_active) values
  ('b2000000-0000-0000-0000-00000000000a', 'B2 worker A', 'worker', true),
  ('b2000000-0000-0000-0000-000000000001', 'B2 worker inactive profile', 'worker', true),
  ('b2000000-0000-0000-0000-000000000002', 'B2 worker inactive status', 'worker', true),
  ('b2000000-0000-0000-0000-000000000003', 'B2 manager linked to worker', 'manager', true),
  ('b2000000-0000-0000-0000-000000000004', 'B2 manager', 'manager', true);
insert into public.branches (id, code, name) values
  ('b2b00000-0000-0000-0000-000000000001', 'B2-TEST-B1', 'B2 test branch 1');
insert into public.manager_branch_access (profile_id, branch_id, role) values
  ('b2000000-0000-0000-0000-000000000004', 'b2b00000-0000-0000-0000-000000000001', 'manager');
insert into public.workplaces (id, branch_id, name, address) values
  ('b2d00000-0000-0000-0000-000000000001', 'b2b00000-0000-0000-0000-000000000001', 'B2 test workplace', 'B2 test address');
insert into public.projects (id, branch_id, name, status, start_date, end_date) values
  ('b2e00000-0000-0000-0000-000000000001', 'b2b00000-0000-0000-0000-000000000001', 'B2 test project', 'recruiting', current_date - 1, current_date + 30);
insert into public.jobs (id, project_id, workplace_id, name) values
  ('b2f00000-0000-0000-0000-000000000001', 'b2e00000-0000-0000-0000-000000000001', 'b2d00000-0000-0000-0000-000000000001', 'B2 test job');
-- The Shift is open for attendance right now: it started 10 minutes ago and ends in 3 hours.
insert into public.shift_slots (id, job_id, starts_at, ends_at, required_workers, status) values
  ('b2a00000-0000-0000-0000-000000000001', 'b2f00000-0000-0000-0000-000000000001', now() - interval '10 minutes', now() + interval '3 hours', 10, 'confirmed');
insert into public.workers (id, staff_code, branch_id, auth_profile_id, display_name, status) values
  ('b2c00000-0000-0000-0000-00000000000a', 'B2-WA', 'b2b00000-0000-0000-0000-000000000001', 'b2000000-0000-0000-0000-00000000000a', 'B2 worker A', 'active'),
  ('b2c00000-0000-0000-0000-000000000001', 'B2-WI', 'b2b00000-0000-0000-0000-000000000001', 'b2000000-0000-0000-0000-000000000001', 'B2 worker inactive profile', 'active'),
  ('b2c00000-0000-0000-0000-000000000002', 'B2-WS', 'b2b00000-0000-0000-0000-000000000001', 'b2000000-0000-0000-0000-000000000002', 'B2 worker inactive status', 'active'),
  ('b2c00000-0000-0000-0000-000000000003', 'B2-WM', 'b2b00000-0000-0000-0000-000000000001', 'b2000000-0000-0000-0000-000000000003', 'B2 manager as worker', 'active'),
  ('b2c00000-0000-0000-0000-00000000000b', 'B2-WB', 'b2b00000-0000-0000-0000-000000000001', null, 'B2 worker B', 'active');
insert into public.assignments (id, shift_slot_id, worker_id, source, status) values
  ('b2800000-0000-0000-0000-00000000000a', 'b2a00000-0000-0000-0000-000000000001', 'b2c00000-0000-0000-0000-00000000000a', 'manager', 'assigned'),
  ('b2800000-0000-0000-0000-000000000001', 'b2a00000-0000-0000-0000-000000000001', 'b2c00000-0000-0000-0000-000000000001', 'manager', 'assigned'),
  ('b2800000-0000-0000-0000-000000000002', 'b2a00000-0000-0000-0000-000000000001', 'b2c00000-0000-0000-0000-000000000002', 'manager', 'assigned'),
  ('b2800000-0000-0000-0000-000000000003', 'b2a00000-0000-0000-0000-000000000001', 'b2c00000-0000-0000-0000-000000000003', 'manager', 'assigned'),
  ('b2800000-0000-0000-0000-00000000000b', 'b2a00000-0000-0000-0000-000000000001', 'b2c00000-0000-0000-0000-00000000000b', 'manager', 'assigned');
-- Deactivate AFTER the assignments exist (assignment integrity may refuse inactive Workers).
update public.profiles set is_active = false where id = 'b2000000-0000-0000-0000-000000000001';
update public.workers set status = 'inactive' where id = 'b2c00000-0000-0000-0000-000000000002';

-- B2-18 definition / privileges (as the migration owner).
select 'B2-18 definition: start/end are SECURITY DEFINER, empty search_path, owner postgres', (count(*) = 2 and bool_and(p.prosecdef) and bool_and(p.proconfig = array['search_path=""']) and bool_and(pg_get_userbyid(p.proowner) = 'postgres'))::text
from pg_proc as p where p.pronamespace = 'public'::regnamespace and p.proname in ('record_worker_start_work', 'record_worker_end_work');
select 'B2-18 definition: both bodies resolve the Worker with private.current_worker_id()', (count(*) = 2 and bool_and(p.prosrc like '%private.current_worker_id()%'))::text
from pg_proc as p where p.pronamespace = 'public'::regnamespace and p.proname in ('record_worker_start_work', 'record_worker_end_work');
select 'B2-18 privilege: only authenticated can execute the attendance RPCs', (has_function_privilege('authenticated', 'public.record_worker_start_work(uuid)', 'EXECUTE') and has_function_privilege('authenticated', 'public.record_worker_end_work(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.record_worker_start_work(uuid)', 'EXECUTE') and not has_function_privilege('anon', 'public.record_worker_end_work(uuid)', 'EXECUTE'))::text;

-- B2-03 / B2-04 / B2-05: rejected principals, Worker RPCs (start and end). No attendance row may appear.
set local role authenticated;
set local request.jwt.claims = '{"sub":"b2000000-0000-0000-0000-000000000001","role":"authenticated"}';
select 'B2-03 start: inactive profile rejected', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-000000000001'')') = 'attendance_worker_required')::text;
select 'B2-03 end: inactive profile rejected', (pg_temp.attempt('select public.record_worker_end_work(''b2800000-0000-0000-0000-000000000001'')') = 'attendance_worker_required')::text;
set local request.jwt.claims = '{"sub":"b2000000-0000-0000-0000-000000000002","role":"authenticated"}';
select 'B2-04 start: inactive Worker status rejected', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-000000000002'')') = 'attendance_worker_required')::text;
select 'B2-04 end: inactive Worker status rejected', (pg_temp.attempt('select public.record_worker_end_work(''b2800000-0000-0000-0000-000000000002'')') = 'attendance_worker_required')::text;
set local request.jwt.claims = '{"sub":"b2000000-0000-0000-0000-000000000003","role":"authenticated"}';
select 'B2-05 start: manager profile linked to a Worker row rejected', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-000000000003'')') = 'attendance_worker_required')::text;
select 'B2-05 end: manager profile linked to a Worker row rejected', (pg_temp.attempt('select public.record_worker_end_work(''b2800000-0000-0000-0000-000000000003'')') = 'attendance_worker_required')::text;

-- B2-07: Manager without a Worker row, and anon.
set local request.jwt.claims = '{"sub":"b2000000-0000-0000-0000-000000000004","role":"authenticated"}';
select 'B2-07 start: Manager rejected', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-00000000000a'')') = 'attendance_worker_required')::text;
reset role;
set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
select 'B2-07 start: anon cannot execute', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-00000000000a'')') like 'permission denied%')::text;
reset role;

select 'B2-03/04/05/07: no attendance row was created for rejected principals', (not exists (select 1 from public.attendance_events where assignment_id in ('b2800000-0000-0000-0000-000000000001', 'b2800000-0000-0000-0000-000000000002', 'b2800000-0000-0000-0000-000000000003', 'b2800000-0000-0000-0000-00000000000a')))::text;

-- B2-08 / B2-01 / B2-02: valid Worker.
set local role authenticated;
set local request.jwt.claims = '{"sub":"b2000000-0000-0000-0000-00000000000a","role":"authenticated"}';
select 'B2-08 start: other Worker assignment rejected', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-00000000000b'')') = 'attendance_assignment_forbidden')::text;
select 'B2-01 start: valid Worker succeeds', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-00000000000a'')') = 'ok')::text;
select 'B2-02 start: duplicate keeps the existing rule', (pg_temp.attempt('select public.record_worker_start_work(''b2800000-0000-0000-0000-00000000000a'')') = 'attendance_start_already_recorded')::text;
select 'B2-01 end: valid Worker succeeds', (pg_temp.attempt('select public.record_worker_end_work(''b2800000-0000-0000-0000-00000000000a'')') = 'ok')::text;
select 'B2-02 end: duplicate keeps the existing rule', (pg_temp.attempt('select public.record_worker_end_work(''b2800000-0000-0000-0000-00000000000a'')') = 'attendance_end_already_recorded')::text;
reset role;
select 'B2-01: exactly one start and one end for the valid Worker, none for the other Worker', ((select count(*) from public.attendance_events where assignment_id = 'b2800000-0000-0000-0000-00000000000a' and event_type = 'start_work') = 1 and (select count(*) from public.attendance_events where assignment_id = 'b2800000-0000-0000-0000-00000000000a' and event_type = 'end_work') = 1 and not exists (select 1 from public.attendance_events where assignment_id = 'b2800000-0000-0000-0000-00000000000b'))::text;

-- B2-10 / B2-12 regression and B2-11 / B2-13 KNOWN LIMITS of option 1 (C2 branches policy and C3 workers
-- policy are not changed here). If option 2 is adopted later, the two "known limit" expectations flip to false.
set local role authenticated;
set local request.jwt.claims = '{"sub":"b2000000-0000-0000-0000-00000000000a","role":"authenticated"}';
select 'B2-10 regression: valid Worker reads own branch', ((select count(*) from public.branches where id = 'b2b00000-0000-0000-0000-000000000001') = 1)::text;
select 'B2-12 regression: valid Worker reads own Worker row only', ((select count(*) from public.workers where id = 'b2c00000-0000-0000-0000-00000000000a') = 1 and (select count(*) from public.workers where id = 'b2c00000-0000-0000-0000-00000000000b') = 0)::text;
set local request.jwt.claims = '{"sub":"b2000000-0000-0000-0000-000000000001","role":"authenticated"}';
select 'B2-11 known limit (option 1): inactive profile can still read its branch', ((select count(*) from public.branches where id = 'b2b00000-0000-0000-0000-000000000001') = 1)::text;
select 'B2-13 known limit (option 1): inactive profile can still read its own Worker row', ((select count(*) from public.workers where id = 'b2c00000-0000-0000-0000-000000000001') = 1)::text;
reset role;

rollback;
