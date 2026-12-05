# CI-3 input comparison (no executor)

> BLOCKED after the new pre-isolation Bash finding. The optional workflow refuses
> before checkout and before any candidate Bash. The existing 11 preflight and 56
> comparator cases remain unchanged; their previous green runs are historical.
> Resumption requires the independently adopted common OpsCue-infra boundary, not
> another PR-side launcher. This turn does not authorize privileged execution.

`validateCi3Input({ ticket, approval, observation, now })` is a pure, dependency-free
comparison of separately supplied records. The result is frozen and always contains
`executionAuthorized: false`. It never reads files, hashes bytes, discovers a target,
connects to a database, executes SQL, calls Auth, loads secrets, or starts processes.
An independent optional workflow runs only these synthetic tests on Node 22.23.3;
no existing workflow or required check is changed. Test data and SQL filenames are
synthetic; no SQL file is created or executed.

## Version 1 contract

Ticket: `version: 1`, `approvalId`, opaque non-secret `environmentId`, complete
lowercase 40-hex `sha`, `operation`, `actor`, `validFrom`, `validUntil`, ordered
`inputs`, positive integer `attempt`, nullable `previousRunId`.

Each input has exactly `path`, complete lowercase 64-hex `sha256`, and
`entryType: "regular"`. Order is significant. Empty/duplicate/case-colliding paths,
absolute/traversal/Windows device paths and link entries are rejected. At most 128
inputs, 240 characters per path. All-zero SHA/hash placeholders are rejected.

Operations: `connection-check`, `migration-apply`, `auth-fixture`,
`auth-rls-rpc-test`. These names describe proposed approval categories; none is
authorized for execution by this module or this PR.

Approval: the same binding fields as the ticket, plus `status: "approved"` and
`retry: { maxAttempts, authorizedAttempt, previousRunId }`. Each attempt requires
an exact approval. `maxAttempts` is bounded to 1..10, not a general retry allowance.
Initial attempt requires both prior-run references to be null. A retry requires
the exact prior run, a failed/stopped result and confirmed cleanup. Unknown results
and successful runs cannot be replayed. Idempotency/replay storage is not implemented.

Observation: `environmentId`, `sha`, `operation`, `actor`, ordered `inputs`,
`previousRun` (null or `{ id, result, cleanupConfirmed }`). `now` is supplied by the
caller. Timestamps must be canonical UTC ISO strings with milliseconds; validity
is `[validFrom, validUntil)`. Unknown/missing fields and exotic objects are rejected
without invoking getters/proxy traps or echoing the supplied content in errors.

## Trust boundary and future gates

The PM approval record must be loaded from a separately protected source; a ticket
cannot approve itself. A reviewed adapter must independently hash the pinned
revision's real files, reject links, obtain target observations, use a trusted
clock, and recheck freshness/identity immediately before any separately approved
operation. This function does not authenticate those records, verify a signature,
prove isolation or perform TOCTOU protection. Identical fabricated records can
match; they still confer no execution authority.

Live executor design, protected approval provenance, credentials, immutable input
acquisition, single-use/replay state, target identity, cleanup/rollback evidence and
operation-specific PM authorization remain future gates. Supabase invitation and
Backend migration plan remain prerequisites for their respective live stages.

Run only the synthetic tests: `node --test scripts/ci3/validate-input.test.mjs`.

The optional `ci3-input-checks.yml` copies the two regular source files into a
dedicated temporary directory and runs them with a cleared environment, non-root
identity, no-new-privs and a separate network/PID namespace. The network namespace
has no configured interfaces or routes. Node's permission model permits reads of
only that input directory; filesystem writes, child processes, workers and native
addons are not enabled. Direct execution of the `node:test` entrypoint avoids the
test-discovery filesystem walk and runs in one process without child-process grants.
No dependencies are installed. Actions/Node acquisition happens before the tests
and may use the network; test execution cannot use that network. The result must
have exactly 56 executed/passing cases and no failure, cancellation, skip or TODO.
This validates the pure comparator, not approval authenticity, live isolation of
the product, an executor or any database operation.

Before any copy, `.github/ci/ci3-stage-inputs.sh` explicitly rejects linked/missing
parent directories and linked/non-regular/missing inputs. It validates both files
before copying either and exits explicitly; it does not rely on `set -e` or an
AND-list to abort. Eleven synthetic Linux cases instrument `cp` and `node` and
require invalid inputs to reach neither operation, including an invalid second
file. The existing 56 comparator cases are unchanged.

The preflight/tests are candidate PR shell code and run as the ordinary runner
user without sudo or credentials. They are not a protected launcher. The fixed OS
namespace/setpriv commands in the optional workflow lower identity before the
candidate Node code; no candidate shell script is passed to sudo. The PR workflow
itself remains PR-editable on an ephemeral, credential-free runner, so this check
is never an authority for privileged/live operations. CI-2C's separately protected
Workflow/launcher boundary remains a distinct future adoption requirement.
