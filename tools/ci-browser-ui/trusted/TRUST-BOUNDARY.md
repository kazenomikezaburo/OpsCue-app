# CI-2C protected control boundary — design, not adoption

Issue #42 remains the management record. PR #44 remains Draft/BLOCKED. No
privileged execution, browser startup, repository creation, protection-setting
change, adoption or merge is authorized by these static artifacts.

## Candidate architecture: a separately protected control repository

Use a PM-controlled control repository whose workflow/code cannot be changed by
an OpsCue product PR. Its default-branch `workflow_dispatch` accepts only an
approval record identifier. The approved record, outside candidate control,
binds the control repository's immutable ID, actual workflow path and SHA,
launcher SHA, actor, product repository and exact candidate SHA/file hashes.
The workflow revision and launcher revision are distinct trust anchors. Pinning
only a script inside a PR-triggered, PR-editable workflow is insufficient.

Do not use `pull_request_target` to check out and execute candidate code. Do not
let a product PR call a privileged reusable workflow with arbitrary commands,
scripts, refs, artifact URLs or paths. Automatic PR events may report that review
is needed, but cannot adopt or authorize the control workflow. Product workflows
remain unprivileged with respect to the separate control repository; their runner
is never used as the protected supervisor. No control-repository credential is
made available to the product repository or candidate runtime.

The static plan rejects product-repository workflow context, PR events, non-main
refs, wrong workflow path/SHA, wrong repository ID/actor, short/unset launcher SHA,
candidate SHA/hash changes, links and candidate launch/package injection. These
are comparisons of supplied records, not authentication of GitHub context or ACLs.
The trusted future adapter must obtain GitHub context directly and authenticate
the PM registry. Candidate-supplied context or a self-consistent forged registry
is not evidence. `executionAuthorized:false` is unconditional.

## Fixed launcher and data-only staging

The trusted control checkout provides provisioning rules, pinned runtime/browser
dependencies, verifier, namespace launcher, isolation guard and case coordinator
from the PM-approved launcher SHA. Reuse the reviewed logic already in #44, but
do not load `verify-sandbox.sh`, `launch-sandbox.sh`, package/lockfiles, guard or
run-isolated coordinator from the product PR. Dependency acquisition is trusted,
separate from execution and cannot run candidate lifecycle scripts.

Only the six UI fixture/spec/server files allowlisted by trusted-plan.mjs may be
staged from the candidate. A future reviewed adapter must obtain the exact Git
objects, verify regular-file type and byte hashes, reject links/path escape and
construct a fresh read-only input tree. No candidate shell, hook, `.git`, `.env`,
credential, socket, arbitrary archive entry or package input enters trusted setup.
Binding hashes without measuring the actual bytes does not satisfy this stage.

The trusted supervisor performs mount/network/PID isolation, mounts only runtime,
trusted dependencies/browser, allowlisted candidate inputs and dedicated output,
then drops UID/GID, groups and all capabilities and sets no-new-privs. Candidate
server/config/spec code executes only afterward. No candidate command is used to
construct the root launch. Runtime has loopback only, no external IPv4/IPv6/DNS,
no host home/socket access and no credentials. File/network violations refuse
before starting any candidate code. Keep existing Preview refusal unchanged.

## Outside lifecycle observations

Reuse #44's normal and forced-exit observation requirements, but a trusted
supervisor must derive host PID/namespace identity from its own child handle and
kernel status channel (for example bubblewrap's documented status FD), not from
candidate-writable marker files. Pin the network namespace FD before release of
the ready/observed handshake. Observe the expected listener before allowing tests.
Normal exit must be 0 with no remaining namespace descendants or listener on 5178.
The long-running parent/detached-child/grandchild case must time out with 124 and
leave no descendants or listener on 5179. Missing/broken observation, unexpected
exit, guard failure, process or listener residue fails closed and preserves logs.
Candidate stdout, trace or markers cannot assert successful cleanup.

These are required static plan fields. The kernel-status adapter, actual protected
workflow and migrated privileged supervisor are NOT implemented/adopted by the
pure planner or template. Their review and live normal/forced/violation proofs
remain prerequisites; syntax/negative tests cannot substitute for those proofs.

## Proposed PR split and PM decisions

1. Keep #44 as the synthetic fixture/candidate PR, with its existing refusal gate.
2. After PM chooses the control repository and protection policy, propose a
   separate control-workflow/launcher PR. It contains reviewed trusted code and a
   data-only acquisition/status-FD adapter. It must not depend on mutable #44 files.
3. PM reviews control ACLs/default-branch protection, allowed dispatch actor,
   approval-record provenance, immutable workflow/launcher/dependency SHAs,
   endpoints/budget/output retention and explicitly adopts/merges the control PR.
4. Only after separate privilege-execution approval run the normal, timeout and
   isolation-violation proofs. Record control + candidate SHAs and evidence in #42.
5. Remove #44's refusal only after the protected workflow is independently proven.
   Product Next.js UI composition/import closure, build and browser acceptance are
   separate from these six synthetic files and need their own approval (#28/#45).

This turn implements only a pure static plan comparator and an inert template.
It does not create a new repository or active privileged workflow. #39/#41 may
proceed independently once their own human reviews/CI/PM merge decision are ready.
