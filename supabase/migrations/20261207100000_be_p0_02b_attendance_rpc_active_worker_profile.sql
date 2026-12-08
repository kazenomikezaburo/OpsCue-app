-- BE-P0-02B (Issue #32), option 1: Worker attendance RPCs reject inactive / non-Worker profiles.
--
-- NOT APPLIED to any database. Static review only (no real-DB verification yet).
-- Proposal (not a final decision): option 1 = fix C1 only. Do not merge before PM approval
-- and the required real-DB acceptance.
--
-- Before (008_worker_attendance_events.sql): record_worker_start_work / record_worker_end_work
-- resolved the caller with
--   workers.auth_profile_id = auth.uid() AND workers.status = 'active'
-- and did not look at public.profiles. A Worker whose profile was deactivated
-- (is_active = false) or whose account_type was not 'worker' could still write attendance events.
--
-- After: the Worker id is resolved with private.current_worker_id() (BE-P0-02, #29), which requires
-- profile is_active = true, account_type = 'worker' and an active linked Worker, and returns NULL
-- otherwise. A NULL result raises the existing attendance_worker_required (42501), so the
-- error contract is unchanged.
--
-- Scope: function bodies only.
--   - CREATE OR REPLACE keeps the existing owner and ACL (EXECUTE revoked from PUBLIC and anon,
--     granted to authenticated in 008). No GRANT/REVOKE here.
--   - Signatures, return type (uuid), LANGUAGE plpgsql, SECURITY DEFINER and SET search_path = ''
--     are unchanged. Everything except the Worker lookup is byte-for-byte the 008 body.
--   - The v_actor_id null check stays; it still raises attendance_not_authenticated first.
-- Out of scope (options 2 / follow-ups in #32): branches policy (C2), workers policy (C3),
-- DB constraint tying workers.auth_profile_id to a worker profile (D), session invalidation (#33).

create or replace function public.record_worker_start_work(p_assignment_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_id uuid := (select auth.uid());
  v_worker_id uuid;
  v_assignment_worker_id uuid;
  v_assignment_status text;
  v_starts_at timestamptz;
  v_ends_at timestamptz;
  v_recorded_at timestamptz;
  v_event_id uuid;
begin
  if v_actor_id is null then
    raise exception using errcode = '42501', message = 'attendance_not_authenticated';
  end if;

  v_worker_id := private.current_worker_id();

  if v_worker_id is null then
    raise exception using errcode = '42501', message = 'attendance_worker_required';
  end if;

  select a.worker_id, a.status, s.starts_at, s.ends_at
  into v_assignment_worker_id, v_assignment_status, v_starts_at, v_ends_at
  from public.assignments as a
  join public.shift_slots as s on s.id = a.shift_slot_id
  where a.id = p_assignment_id
  for update of a;

  if not found or v_assignment_worker_id <> v_worker_id then
    raise exception using errcode = '42501', message = 'attendance_assignment_forbidden';
  end if;

  if v_assignment_status not in ('assigned', 'confirmed') then
    raise exception using errcode = '23514', message = 'attendance_assignment_inactive';
  end if;

  v_recorded_at := clock_timestamp();
  if v_recorded_at < v_starts_at - interval '60 minutes'
     or v_recorded_at >= v_ends_at then
    raise exception using errcode = '23514', message = 'attendance_start_not_open';
  end if;

  if exists (
    select 1
    from public.attendance_events as e
    where e.assignment_id = p_assignment_id
      and e.event_type = 'start_work'
  ) then
    raise exception using errcode = '23505', message = 'attendance_start_already_recorded';
  end if;

  if exists (
    select 1
    from public.attendance_events as e
    where e.assignment_id = p_assignment_id
      and e.event_type = 'end_work'
  ) then
    raise exception using errcode = '23514', message = 'attendance_event_order_invalid';
  end if;

  insert into public.attendance_events (
    assignment_id,
    event_type,
    server_received_at,
    source
  ) values (
    p_assignment_id,
    'start_work',
    v_recorded_at,
    'worker'
  )
  returning id into v_event_id;

  return v_event_id;
end;
$$;

create or replace function public.record_worker_end_work(p_assignment_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_actor_id uuid := (select auth.uid());
  v_worker_id uuid;
  v_assignment_worker_id uuid;
  v_assignment_status text;
  v_start_at timestamptz;
  v_recorded_at timestamptz;
  v_event_id uuid;
begin
  if v_actor_id is null then
    raise exception using errcode = '42501', message = 'attendance_not_authenticated';
  end if;

  v_worker_id := private.current_worker_id();

  if v_worker_id is null then
    raise exception using errcode = '42501', message = 'attendance_worker_required';
  end if;

  select a.worker_id, a.status
  into v_assignment_worker_id, v_assignment_status
  from public.assignments as a
  where a.id = p_assignment_id
  for update;

  if not found or v_assignment_worker_id <> v_worker_id then
    raise exception using errcode = '42501', message = 'attendance_assignment_forbidden';
  end if;

  if v_assignment_status not in ('assigned', 'confirmed') then
    raise exception using errcode = '23514', message = 'attendance_assignment_inactive';
  end if;

  select e.server_received_at
  into v_start_at
  from public.attendance_events as e
  where e.assignment_id = p_assignment_id
    and e.event_type = 'start_work';

  if v_start_at is null then
    raise exception using errcode = '23514', message = 'attendance_start_missing';
  end if;

  if exists (
    select 1
    from public.attendance_events as e
    where e.assignment_id = p_assignment_id
      and e.event_type = 'end_work'
  ) then
    raise exception using errcode = '23505', message = 'attendance_end_already_recorded';
  end if;

  v_recorded_at := clock_timestamp();
  if v_recorded_at < v_start_at then
    raise exception using errcode = '23514', message = 'attendance_event_order_invalid';
  end if;

  insert into public.attendance_events (
    assignment_id,
    event_type,
    server_received_at,
    source
  ) values (
    p_assignment_id,
    'end_work',
    v_recorded_at,
    'worker'
  )
  returning id into v_event_id;

  return v_event_id;
end;
$$;
