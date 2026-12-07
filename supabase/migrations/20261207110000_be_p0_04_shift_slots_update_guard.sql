-- BE-P0-04 (Issue #35), option X: guard shift_slots edits against concurrent applications / assignments.
--
-- NOT APPLIED to any database. Static review only (no real-DB verification yet).
-- Proposal (not a final decision): option X = BEFORE UPDATE trigger on public.shift_slots.
-- Option Y (an edit RPC) is the alternative. Do not merge before PM approval and the required
-- real-DB acceptance.
--
-- Problem: the writer RPCs (apply_to_own_shift, review_shift_application, ensure_candidate_assignment,
-- create_assignment_from_application, save_shift_placement_plan) lock the shift_slots row FOR UPDATE and
-- count / check inside the transaction. The app-side edit (lib/admin/projects/update-shift-core.ts) reads
-- the counts in separate queries and then updates guarded only by updated_at. Child inserts do not change
-- the parent's updated_at, so the guard does not detect them. Races:
--   R1  required_workers is cut below the number of active assignments created in between.
--   R2  starts_at / ends_at change after an application or assignment was created in between.
--   R3  break_minutes changes after an assignment was created in between.
--
-- Fix: a BEFORE UPDATE ROW trigger re-checks the same three rules the app already enforces, inside the
-- UPDATE statement. PostgreSQL locks the target row before a BEFORE ROW trigger runs, and every writer RPC
-- takes the same row lock first, so each pair of operations is serialized: either the writer commits first
-- (the trigger sees its rows and rejects the edit) or the edit commits first (the writer then reads the
-- new values after acquiring the lock). The function is VOLATILE (default), so each query inside it takes
-- a fresh snapshot under READ COMMITTED.
--
-- Rules (mirroring updateShiftCore; ACTIVE = 'assigned', 'confirmed', 'completed'):
--   1. required_workers < number of ACTIVE assignments            -> rejected   (R1)
--   2. starts_at or ends_at changes and the shift has any shift_applications row or any ACTIVE
--      assignment                                                   -> rejected   (R2)
--   3. break_minutes changes and the shift has any ACTIVE assignment -> rejected   (R3)
-- Not enforced here: the "already started" time rule (time based, not a race) and every other column.
--
-- Scope / safety:
--   - Additive only: one new function in schema private and one new trigger. No existing object is altered.
--   - SECURITY DEFINER with SET search_path = '' and fully qualified names, so RLS on the child tables can
--     never hide a row from the check (fail closed). EXECUTE is revoked from PUBLIC, anon and authenticated
--     (same pattern as private.emit_project_history_from_shift); a trigger does not need an EXECUTE grant.
--   - The trigger fires only when one of the four guarded columns is present in the UPDATE target list, and
--     the function returns immediately when none of the guarded values actually changed.
--   - Errors use SQLSTATE 23514 with stable messages. The app currently maps unexpected errors to its
--     generic message, which is safe; friendlier mapping is an optional follow-up (out of scope here).
--   - Side effect on existing integration SQL: scripts/integration/sql/p0-3-review-warning-fingerprint-test.sql
--     (case 7, "precision") updates ends_at of a shift that has applications. It would now be rejected
--     and needs a PM decision on how to adjust that fixture. Not modified here.

create function private.guard_shift_slots_update()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_time_changed boolean;
  v_break_changed boolean;
  v_capacity_changed boolean;
  v_active_count integer;
begin
  v_time_changed := new.starts_at is distinct from old.starts_at
    or new.ends_at is distinct from old.ends_at;
  v_break_changed := new.break_minutes is distinct from old.break_minutes;
  v_capacity_changed := new.required_workers is distinct from old.required_workers;

  if not (v_time_changed or v_break_changed or v_capacity_changed) then
    return new;
  end if;

  select count(*)
  into v_active_count
  from public.assignments as a
  where a.shift_slot_id = old.id
    and a.status in ('assigned', 'confirmed', 'completed');

  if v_capacity_changed and new.required_workers < v_active_count then
    raise exception using errcode = '23514', message = 'shift_capacity_below_active_assignments';
  end if;

  if v_break_changed and v_active_count > 0 then
    raise exception using errcode = '23514', message = 'shift_break_locked_by_assignments';
  end if;

  if v_time_changed and (
    v_active_count > 0
    or exists (
      select 1
      from public.shift_applications as sa
      where sa.shift_slot_id = old.id
    )
  ) then
    raise exception using errcode = '23514', message = 'shift_time_locked_by_applications_or_assignments';
  end if;

  return new;
end;
$$;

create trigger guard_shift_slots_update
before update of starts_at, ends_at, required_workers, break_minutes on public.shift_slots
for each row execute function private.guard_shift_slots_update();

revoke all on function private.guard_shift_slots_update() from public, anon, authenticated;
