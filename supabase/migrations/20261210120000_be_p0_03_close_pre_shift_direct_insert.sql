-- BE-P0-03 (Issue #34), option A: close the direct INSERT path on public.pre_shift_confirmations.
--
-- NOT APPLIED to any database. Static review only (no real-DB verification yet).
-- Proposal (not a final decision): option A = close the direct INSERT and unify on the RPC
-- public.submit_own_pre_shift_confirmation. Option B (keep the INSERT and enforce the RPC's rules in a
-- BEFORE INSERT trigger) is the alternative. The acceptance boundary / cross-day / proxy rules are
-- still open in DEC-04 / DEC-05, so this proposal does not enact them. Do not merge before PM approval
-- and the required real-DB acceptance.
--
-- Problem: authenticated can INSERT into pre_shift_confirmations directly (re-granted in
-- 20260927072901_ocv1_preserve_pre_shift_insert_contract.sql), and the INSERT policy
-- (private.worker_can_confirm_assignment) is weaker than the RPC:
--   - does not require assignment status assigned/confirmed, nor a non-cancelled shift
--   - does not require the opening time (start day 00:00 JST) - any time before starts_at is accepted
--   - the client can set submitted_at / id (no column-level restriction)
--   - does not take the assignment row lock
-- so the two paths can drift as DEC-04/05 change the RPC.
--
-- After:
--   1. authenticated no longer has INSERT on the table, so no direct INSERT
--      reaches RLS at all (fail closed).
--   2. The worker INSERT policy is dropped so a future re-grant cannot silently re-open the path.
--      (The System admin and Manager INSERT paths were already removed earlier: the System admin INSERT
--      policy was dropped in 007 and again in 20260927071949, and Managers never had one.)
-- Unchanged: SELECT policies/grants, the update restrictions, the planned-time validation trigger
-- (it still applies to every insert path, including the RPC), the RPC and its ACL. The RPC and other
-- SECURITY DEFINER functions are unaffected because they run with their owner's privileges.
--
-- Known conflicts (not changed here, need a PM decision):
--   - scripts/integration/worker-journey-projection-test.mjs asserts that the authenticated INSERT
--     grant is preserved and that a direct worker INSERT is rejected with pre_shift_planned_time_invalid.
--     Both assertions encode the contract that 20260927072901 deliberately kept; with this migration the
--     grant assertion fails and the direct INSERT fails earlier with "permission denied".
--   - Application code only reads this table and writes through the RPC (app/actions/pre-shift-confirmations.ts);
--     no direct client INSERT was found. Other users of the compatibility path (for example the work
--     tracked in PR #11) were not found in this repository and need confirmation.

revoke insert on table public.pre_shift_confirmations from authenticated;

drop policy "Workers can create own pre shift confirmations"
on public.pre_shift_confirmations;
