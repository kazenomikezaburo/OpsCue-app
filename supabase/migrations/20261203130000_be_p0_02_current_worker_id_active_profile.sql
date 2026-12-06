-- BE-P0-02 (Issue #29): align private.current_worker_id() with the application-side Worker conditions.
--
-- NOT APPLIED to any database. Static review only (no real-DB verification yet).
-- Do not merge before the required real-DB acceptance (NEG-01) is complete.
--
-- Before: the helper (002_rls_policies.sql) returned the Worker id when
--   workers.auth_profile_id = auth.uid() AND workers.status = 'active',
-- and did not look at public.profiles. A Worker whose profile was deactivated, or whose
-- account_type was not 'worker', could still be resolved as the current Worker.
--
-- After: the Worker id is returned only when ALL of the following hold; otherwise NULL
--   1. an authenticated principal exists (auth.uid() is not null)
--   2. a public.profiles row exists for it
--   3. that profile is active (is_active = true)
--   4. that profile has account_type = 'worker'
--   5. a public.workers row is linked to it (workers.auth_profile_id = profiles.id)
--   6. that Worker is active (status = 'active')
-- This is the same three-condition test (profile active, Worker role, active Worker) that the
-- OCV1 journey / incident RPCs already apply inline, and that private.is_active_worker_profile
-- applies for LINE.
--
-- Scope: this migration changes ONLY the function body.
--   - CREATE OR REPLACE keeps the existing owner and the existing ACL (EXECUTE revoked from
--     PUBLIC and anon, granted to authenticated in 002_rls_policies.sql). No GRANT/REVOKE here.
--   - Signature, return type (uuid), LANGUAGE sql, STABLE, SECURITY DEFINER and
--     SET search_path = '' are unchanged. All relations are schema-qualified.
--   - workers.auth_profile_id is UNIQUE (001_initial_schema.sql), so at most one row matches.
--   - NULL result fails closed: every dependent RLS policy / helper compares against the
--     returned id, and every dependent RPC treats a NULL Worker id as "not available".
-- Out of scope (tracked separately in Issue #29 / follow-up tasks): authorization paths that do
-- not call this helper, invalidation of sessions issued before deactivation, BE-P0-03 and
-- BE-P0-04.

create or replace function private.current_worker_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select w.id
  from public.profiles as p
  join public.workers as w
    on w.auth_profile_id = p.id
   and w.status = 'active'
  where p.id = (select auth.uid())
    and p.account_type = 'worker'
    and p.is_active = true;
$$;
