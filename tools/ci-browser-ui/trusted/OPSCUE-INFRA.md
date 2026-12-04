# OpsCue-infra adoption candidate — not created or authorized

Issue #42 is the management record; PR #44 remains Draft/BLOCKED. This document
and `opscue-infra-candidate.json` refine the existing separate-control design.
No repository, permission, branch rule, environment, secret, budget or privileged
execution is created by these artifacts. All adoption fields remain unset.

## Scope and duplication

Candidate: `kazenomikezaburo/OpsCue-infra`, PM-owned, initially only the protected
CI-2C Workflow, launcher, data-only acquisition and outside supervisor. The visible
owner inventory was checked on 2026-12-05 JST: four repositories were returned and
none had this name. Connected-app inventory was also checked; it is not proof of
repositories outside that connection. No existing repository was changed.

OpsCue-app remains the product/CI/fixture record. Existing product IaC, legacy and
demo responsibilities are not moved or duplicated. Only reviewed CI-2C control
code would be extracted in a separate Infra PR; #44 retains candidate UI/spec files.
Private repository names/content and account billing details are not copied here.

## Visibility and access proposal

Initial proposal: **public**, containing reviewed control code and synthetic-only
metadata. Never store credentials, real connection information, personal data,
internal original specifications or real approval/production records there. If
those become necessary, stop and separately decide visibility and storage.

PM is the sole administrative owner. No product token, bot or Pullfrog receives
control-repository write/admin permission. FE/BE begin with public read access;
permission to submit required reviews as collaborators is a separate PM decision.
GitHub required approvals count authorized reviewers, not arbitrary public comments.
If two independent eligible human reviewers are not available, merging control
changes remains blocked; do not reduce the existing important-PR two-review rule.

GitHub documents branch protection for public Free repositories. Private branch
protection needs an eligible paid plan. Account-plan eligibility is unverified;
no subscription change is proposed as an authorized action. Private required
Environment reviewers are also plan-limited. If equivalent enforcement is not
available, do not silently adopt a weaker private configuration.

Sources: [branch protection](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches),
[Environment availability](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

## Proposed protection and approval roles

Protect `main` and a separate `approvals` ledger branch: PR-only changes, two
eligible non-author human approvals for this security-sensitive scope, dismiss
stale approvals, final-push approval by another person, conversation resolution,
no force push/deletion and no admin bypass. A static control-validation check is
a proposed new-repository condition, not a change to OpsCue-app required checks.
PM makes adoption/merge decisions. Actual personal-account enforcement of who
may merge/dispatch must be verified before adoption; an operational PM-only rule
must not be reported as a platform-enforced ACL. Consider organization ownership
only if its required finer-grained controls are separately approved.

For eventual privileged jobs, pre-create and verify a dedicated Environment with
PM required review, no administrator bypass and `main` only. Do not rely on merely
naming an Environment: GitHub can auto-create an unprotected one. Default proposal:
a designated BE/FE operator dispatches, PM approves the Environment with self-review
disabled. PM-dispatched runs are refused unless a separately designated independent
human approver is approved. This avoids an impossible PM self-approval requirement.
No Environment, reviewer or permission is configured in this task.

## Workflow and launcher SHA binding

The trusted Workflow lives only in OpsCue-infra `main`; it is not a privileged
reusable workflow callable with product-PR commands. The PM record separately pins
the actual Workflow commit SHA, launcher commit SHA, dependency/runtime/browser
versions and hashes. Obtain Workflow identity directly from the control GitHub run,
including numeric repository ID, workflow path, ref/SHA, actor, run ID and attempt.
Never use candidate-provided context or an action/check name as provenance.

Keeping approval records on the separately protected `approvals` branch avoids a
self-referential Workflow-SHA cycle when a ticket is added to the same repository.
Capture the exact ledger commit and ticket hash once. Neither ledger edits nor a
new product push changes the approved Workflow/launcher/candidate references.
Missing, mutable, mismatched, expired or unverified bindings refuse execution.

## Product input handoff and independent PM record

Dispatch accepts an approval ID only. A non-privileged request phase exposes its
GitHub run ID; PM binds exactly that run ID and attempt 1 to a reviewed ledger
record before approving the privileged Environment job. Duplicate dispatches have
different IDs and refuse; reruns with attempt >1 refuse and need a new record.
There is one fixed supervisor job per approved run. A concurrency group alone is
not a replay lock. Persist success/failure/cleanup evidence and do not auto-retry.
The adapter enforcing this is still unimplemented and requires review.

The ticket contains approval ID, allowed run/attempt, operator and approver,
Workflow/launcher/ledger SHAs, product repository/PR/complete head SHA, ordered
allowlisted file hashes/types, synthetic-only operation, validity window, one-run
limit, output policy and stop/recovery conditions. Human approval and data matching
are separate gates. No real credential or connection value belongs in the ticket.

Acquire exact Git objects from OpsCue-app as data. Recheck approved PR/head identity,
verify bytes, regular-file type, manifest hash and freshness; reject path escape,
links, arbitrary archives and candidate commands. The six allowlisted fixture,
spec/config/server files are the only candidate runtime inputs. Packages, lockfiles,
launcher/verifier/guard/coordinator, provisioning and privileged argv are from the
trusted launcher/toolchain reference only. Candidate code never runs during setup.

## Isolation and outside supervision

Reuse the reviewed namespace/mount/privilege-drop logic, then finish the separate
data-acquisition and kernel-status adapters in the Infra PR. Candidate execution
starts only after read-only input mounts, dedicated output/tmp/proc/dev, network
and PID separation, non-root identity, no-new-privs and full capability drop.
No host home, Unix socket, credentials or external IPv4/IPv6/DNS access is exposed.

The trusted supervisor derives process identity from its child handle and kernel
status FD, not candidate-writable namespace/ready markers. Pin the network namespace
before releasing the handshake; verify listeners while running and absence after
exit. Logs/results are bound to control/launcher/candidate/ledger SHAs and run ID.
Candidate-produced TAP/screenshots cannot certify isolation or successful cleanup.

## Separate live validation plan (not executed)

| Case | Required outside evidence |
| --- | --- |
| Normal | Known 5178 listener exists; exit 0; all descendants and listener disappear |
| Forced | Long-running parent/detached child/grandchild, 5179 listener; timeout 124; all disappear |
| File violation | Non-secret host sentinel/socket inaccessible; prohibited mount refuses before candidate starts |
| Network violation | Added active synthetic interface refuses; normal loopback works; external IPv4/IPv6/DNS denied |
| Trust/replay violation | Wrong Workflow/launcher SHA, repo/actor/run/attempt, file hash/link, expired ticket or reused run refuses |
| Observation failure | Missing/broken kernel status, unmatched namespace, unexpected exit or residue fails closed |

Failure stops that run and preserves bounded evidence. Cleanup uncertainty prohibits
retry. PM selects a new approval ID only after cause, target, process/listener state,
input hashes and rollback/recovery responsibility are reviewed. Existing #44 refusal
cannot be removed by these static artifacts. Next.js product imports/build/route/
Auth/Action/real zoom/browser acceptance remain separate #28/#45 gates.

## Actions usage and cost proposal

Use only a standard GitHub-hosted Ubuntu runner, one job, 10-minute timeout,
manual approved dispatch, no schedule/matrix/automatic retry, no larger runner,
no self-hosted/production machine, no Pullfrog/model invocation, no artifact upload
or dependency cache initially. Proposed planning cap: 20 approved attempts/month,
at most 200 runner-minutes; this is a proposal, not an implemented spending limit.

GitHub currently lists standard public-repository runners as free compute. For a
private-repository fully metered comparison, its documented standard Linux example
uses USD 0.006/minute: 10 minutes is USD 0.06 and 200 minutes USD 1.20 before included
usage. Other account usage shares the allowance; failed/retried runs still consume
time. Storage, larger runners, subscriptions and external/model charges are separate.
No account balance, entitlement or actual bill was inspected. Confirm eligibility,
storage policy, usage cap and PM authorization before any execution or paid choice.
[GitHub billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions).

## PM decisions still required

Visibility/ownership; collaborator review and dispatch roles; enforceable protection
and Environment rules; independent ticket provenance/run binding; reviewed immutable
Workflow/launcher/dependency SHAs; acquisition and kernel-status implementation PR;
budget/output retention; repository creation; adoption/merge; privileged live proofs.
Every item is separate from this design/static-preparation approval.
