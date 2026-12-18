-- BE-P0-03 (Issue #34), option A: acceptance SQL for closing the direct INSERT on pre_shift_confirmations (NEG-02).
-- (run AFTER 20261210120000_be_p0_03_close_pre_shift_direct_insert.sql)
--
-- NOT EXECUTED. Written for review only. Running it needs the separate, explicit approval for
-- real-DB acceptance and a dedicated isolated database. All checks must be true.
-- One transaction, rolled back. ASCII only. Synthetic data only (example.invalid addresses).
--
-- Covered: ACL / policy definition, direct DML denied for every principal and every input shape that the old
-- policy accepted or mishandled, and the RPC (the only write path) keeps its own rules.
-- NOT coverable in plain SQL: HTTP behaviour through PostgREST with a real JWT, the Server Action, and any
-- change of the acceptance boundary (DEC-04 / DEC-05 are still open).
-- Known impact: scripts/integration/worker-journey-projection-test.mjs asserts that the authenticated INSERT
-- grant is preserved and that a direct Worker INSERT fails with pre_shift_planned_time_invalid. Both assertions
-- are expected to fail under option A (see the PR text); the file is not changed here.

begin;

select 'guard: no cron schema (isolated DB)', (not exists (select 1 from pg_namespace where nspname = 'cron'))::text;
select 'guard: fixture ids unused', (not exists (select 1 from auth.users where id::text like 'b3000000-%') and not exists (select 1 from public.branches where code like 'B3-TEST-%'))::text;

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
-- Helper: run the RPC and return its result code.
create function pg_temp.submit(p_assignment uuid, p_wake timestamptz default null) returns text
language plpgsql
as $$
declare
  v jsonb;
begin
  v := public.submit_own_pre_shift_confirmation(p_assignment, true, 'good', p_wake, null);
  return v ->> 'code';
exception when others then
  return sqlstate || ':' || sqlerrm;
end;
$$;

-- Synthetic principals: WA valid Worker | WB other Worker | WI Worker with an inactive profile | MG Manager | SA System Admin.
insert into auth.users (id, aud, role, email) values
  ('b3000000-0000-0000-0000-00000000000a', 'authenticated', 'authenticated', 'b3-wa@example.invalid'),
  ('b3000000-0000-0000-0000-00000000000b', 'authenticated', 'authenticated', 'b3-wb@example.invalid'),
  ('b3000000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'b3-wi@example.invalid'),
  ('b3000000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'b3-mg@example.invalid'),
  ('b3000000-0000-0000-0000-000000000005', 'authenticated', 'authenticated', 'b3-sa@example.invalid');
insert into public.profiles (id, display_name, account_type, is_active) values
  ('b3000000-0000-0000-0000-00000000000a', 'B3 worker A', 'worker', true),
  ('b3000000-0000-0000-0000-00000000000b', 'B3 worker B', 'worker', true),
  ('b3000000-0000-0000-0000-000000000001', 'B3 worker inactive profile', 'worker', true),
  ('b3000000-0000-0000-0000-000000000004', 'B3 manager', 'manager', true),
  ('b3000000-0000-0000-0000-000000000005', 'B3 system admin', 'system_admin', true);
insert into public.branches (id, code, name) values
  ('b3b00000-0000-0000-0000-000000000001', 'B3-TEST-B1', 'B3 test branch 1');
insert into public.manager_branch_access (profile_id, branch_id, role) values
  ('b3000000-0000-0000-0000-000000000004', 'b3b00000-0000-0000-0000-000000000001', 'manager');
insert into public.workplaces (id, branch_id, name, address) values
  ('b3d00000-0000-0000-0000-000000000001', 'b3b00000-0000-0000-0000-000000000001', 'B3 test workplace', 'B3 test address');
insert into public.projects (id, branch_id, name, status, start_date, end_date) values
  ('b3e00000-0000-0000-0000-000000000001', 'b3b00000-0000-0000-0000-000000000001', 'B3 test project', 'recruiting', current_date, current_date + 30);
insert into public.jobs (id, project_id, workplace_id, name) values
  ('b3f00000-0000-0000-0000-000000000001', 'b3e00000-0000-0000-0000-000000000001', 'b3d00000-0000-0000-0000-000000000001', 'B3 test job');
insert into public.workers (id, staff_code, branch_id, auth_profile_id, display_name, status) values
  ('b3c00000-0000-0000-0000-00000000000a', 'B3-WA', 'b3b00000-0000-0000-0000-000000000001', 'b3000000-0000-0000-0000-00000000000a', 'B3 worker A', 'active'),
  ('b3c00000-0000-0000-0000-00000000000b', 'B3-WB', 'b3b00000-0000-0000-0000-000000000001', 'b3000000-0000-0000-0000-00000000000b', 'B3 worker B', 'active'),
  ('b3c00000-0000-0000-0000-000000000001', 'B3-WI', 'b3b00000-0000-0000-0000-000000000001', 'b3000000-0000-0000-0000-000000000001', 'B3 worker inactive profile', 'active');
-- Shifts (non-overlapping for Worker A):
--  sV +20h  open for confirmation (the opening time is the start day 00:00 JST minus one day, always past for +20h)
--  sC +40h  Worker A assignment is cancelled
--  sX +60h  the Shift is cancelled
--  sE +5d   not open yet
insert into public.shift_slots (id, job_id, starts_at, ends_at, required_workers, status) values
  ('b3a00000-0000-0000-0000-000000000001', 'b3f00000-0000-0000-0000-000000000001', now() + interval '20 hours', now() + interval '28 hours', 10, 'confirmed'),
  ('b3a00000-0000-0000-0000-000000000002', 'b3f00000-0000-0000-0000-000000000001', now() + interval '40 hours', now() + interval '48 hours', 10, 'confirmed'),
  ('b3a00000-0000-0000-0000-000000000003', 'b3f00000-0000-0000-0000-000000000001', now() + interval '60 hours', now() + interval '68 hours', 10, 'confirmed'),
  ('b3a00000-0000-0000-0000-000000000004', 'b3f00000-0000-0000-0000-000000000001', now() + interval '5 days', now() + interval '5 days 8 hours', 10, 'confirmed');
insert into public.assignments (id, shift_slot_id, worker_id, source, status) values
  ('b3800000-0000-0000-0000-0000000000a1', 'b3a00000-0000-0000-0000-000000000001', 'b3c00000-0000-0000-0000-00000000000a', 'manager', 'assigned'),
  ('b3800000-0000-0000-0000-0000000000a2', 'b3a00000-0000-0000-0000-000000000002', 'b3c00000-0000-0000-0000-00000000000a', 'manager', 'cancelled_by_company'),
  ('b3800000-0000-0000-0000-0000000000a3', 'b3a00000-0000-0000-0000-000000000003', 'b3c00000-0000-0000-0000-00000000000a', 'manager', 'assigned'),
  ('b3800000-0000-0000-0000-0000000000a4', 'b3a00000-0000-0000-0000-000000000004', 'b3c00000-0000-0000-0000-00000000000a', 'manager', 'assigned'),
  ('b3800000-0000-0000-0000-0000000000b1', 'b3a00000-0000-0000-0000-000000000001', 'b3c00000-0000-0000-0000-00000000000b', 'manager', 'assigned'),
  ('b3800000-0000-0000-0000-000000000011', 'b3a00000-0000-0000-0000-000000000001', 'b3c00000-0000-0000-0000-000000000001', 'manager', 'assigned');
update public.shift_slots set status = 'cancelled' where id = 'b3a00000-0000-0000-0000-000000000003';
update public.profiles set is_active = false where id = 'b3000000-0000-0000-0000-000000000001';

-- Definition / privileges.
select 'definition: authenticated has no INSERT, UPDATE or DELETE on the table, SELECT stays', (not has_table_privilege('authenticated', 'public.pre_shift_confirmations', 'INSERT') and not has_table_privilege('authenticated', 'public.pre_shift_confirmations', 'UPDATE') and not has_table_privilege('authenticated', 'public.pre_shift_confirmations', 'DELETE') and has_table_privilege('authenticated', 'public.pre_shift_confirmations', 'SELECT'))::text;
select 'definition: anon has no privilege on the table', (not has_table_privilege('anon', 'public.pre_shift_confirmations', 'INSERT') and not has_table_privilege('anon', 'public.pre_shift_confirmations', 'SELECT'))::text;
select 'definition: Worker INSERT policy is gone', (not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'pre_shift_confirmations' and cmd = 'INSERT' and policyname = 'Workers can create own pre shift confirmations'))::text;
select 'definition: SELECT policies are unchanged (Worker, Manager, System admin)', ((select count(*) from pg_policies where schemaname = 'public' and tablename = 'pre_shift_confirmations' and cmd = 'SELECT') = 3)::text;
select 'definition: planned-time validation trigger still present', (exists (select 1 from pg_trigger where tgrelid = 'public.pre_shift_confirmations'::regclass and tgname = 'validate_pre_shift_planned_times_before_insert' and not tgisinternal))::text;
select 'definition: RPC ACL unchanged (authenticated yes, anon no)', (has_function_privilege('authenticated', 'public.submit_own_pre_shift_confirmation(uuid,boolean,text,timestamptz,timestamptz)', 'EXECUTE') and not has_function_privilege('anon', 'public.submit_own_pre_shift_confirmation(uuid,boolean,text,timestamptz,timestamptz)', 'EXECUTE'))::text;

-- NEG-02: direct DML is denied for every principal, before RLS is even evaluated.
set local role authenticated;
set local request.jwt.claims = '{"sub":"b3000000-0000-0000-0000-00000000000a","role":"authenticated"}';
select 'NEG-02 valid Worker, valid assignment, direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000a1', true, 'good')$q$) like '42501:permission denied%')::text;
select 'NEG-02 not open yet (assignment on +5d), direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000a4', true, 'good')$q$) like '42501:permission denied%')::text;
select 'NEG-02 cancelled assignment, direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000a2', true, 'good')$q$) like '42501:permission denied%')::text;
select 'NEG-02 cancelled Shift, direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000a3', true, 'good')$q$) like '42501:permission denied%')::text;
select 'NEG-02 other Worker assignment, direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000b1', true, 'good')$q$) like '42501:permission denied%')::text;
select 'NEG-02 tampered management columns (id, submitted_at), direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(id, assignment_id, can_work, health_status, submitted_at) values ('b3900000-0000-0000-0000-000000000001', 'b3800000-0000-0000-0000-0000000000a1', true, 'good', now() - interval '3 days')$q$) like '42501:permission denied%')::text;
select 'NEG-02 direct UPDATE and DELETE stay denied', (pg_temp.attempt($q$update public.pre_shift_confirmations set can_work = false$q$) like '42501:permission denied%' and pg_temp.attempt($q$delete from public.pre_shift_confirmations$q$) like '42501:permission denied%')::text;
set local request.jwt.claims = '{"sub":"b3000000-0000-0000-0000-000000000001","role":"authenticated"}';
select 'NEG-02 inactive profile, direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-000000000011', true, 'good')$q$) like '42501:permission denied%')::text;
set local request.jwt.claims = '{"sub":"b3000000-0000-0000-0000-000000000004","role":"authenticated"}';
select 'NEG-02 Manager, direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000a1', true, 'good')$q$) like '42501:permission denied%')::text;
set local request.jwt.claims = '{"sub":"b3000000-0000-0000-0000-000000000005","role":"authenticated"}';
select 'NEG-02 System admin, direct INSERT denied (no INSERT policy and no grant)', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000a1', true, 'good')$q$) like '42501:permission denied%')::text;
reset role;
set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
select 'NEG-02 anon, direct INSERT denied', (pg_temp.attempt($q$insert into public.pre_shift_confirmations(assignment_id, can_work, health_status) values ('b3800000-0000-0000-0000-0000000000a1', true, 'good')$q$) like '42501:permission denied%')::text;
reset role;
select 'NEG-02 no confirmation row exists after all denied direct INSERTs', (not exists (select 1 from public.pre_shift_confirmations where assignment_id::text like 'b3800000-%'))::text;

-- The RPC is the only write path and keeps its own rules.
set local role authenticated;
set local request.jwt.claims = '{"sub":"b3000000-0000-0000-0000-00000000000a","role":"authenticated"}';
select 'RPC: other Worker assignment is NOT_FOUND', (pg_temp.submit('b3800000-0000-0000-0000-0000000000b1') = 'NOT_FOUND')::text;
select 'RPC: not open yet is NOT_OPEN', (pg_temp.submit('b3800000-0000-0000-0000-0000000000a4') = 'NOT_OPEN')::text;
select 'RPC: cancelled assignment is CLOSED', (pg_temp.submit('b3800000-0000-0000-0000-0000000000a2') = 'CLOSED')::text;
select 'RPC: cancelled Shift is CLOSED', (pg_temp.submit('b3800000-0000-0000-0000-0000000000a3') = 'CLOSED')::text;
select 'RPC: planned wake time in the past is INVALID_PLANNED_TIME', (pg_temp.submit('b3800000-0000-0000-0000-0000000000a1', now() - interval '1 hour') = 'INVALID_PLANNED_TIME')::text;
select 'RPC: valid submission is SUBMITTED', (pg_temp.submit('b3800000-0000-0000-0000-0000000000a1') = 'SUBMITTED')::text;
select 'RPC: duplicate submission is ALREADY_SUBMITTED', (pg_temp.submit('b3800000-0000-0000-0000-0000000000a1') = 'ALREADY_SUBMITTED')::text;
set local request.jwt.claims = '{"sub":"b3000000-0000-0000-0000-000000000001","role":"authenticated"}';
select 'RPC: inactive profile is FORBIDDEN', (pg_temp.submit('b3800000-0000-0000-0000-000000000011') = 'FORBIDDEN')::text;
reset role;
set local role anon;
set local request.jwt.claims = '{"role":"anon"}';
select 'RPC: anon cannot execute', (pg_temp.submit('b3800000-0000-0000-0000-0000000000a1') like '42501:permission denied%')::text;
reset role;
select 'RPC: exactly one row was written, server-side submitted_at, for the valid submission only', ((select count(*) from public.pre_shift_confirmations where assignment_id::text like 'b3800000-%') = 1 and (select count(*) from public.pre_shift_confirmations where assignment_id = 'b3800000-0000-0000-0000-0000000000a1' and submitted_at between now() - interval '1 minute' and clock_timestamp()) = 1)::text;

rollback;
