> BLOCKED after review of head 6236fa3. The workflow intentionally refuses before
> checkout/provisioning/privileged execution: CI_BROWSER_TRUSTED_LAUNCHER_REQUIRED.
> Earlier green browser/timeout results are historical, not acceptance of this head.

## Protected launcher adoption required

The privileged workflow/launcher must come from a separately reviewed, protected
reference with a PM-approved immutable SHA. Candidate PR files must only execute
after mount/network separation and privilege drop. The current main does not
contain that trusted launcher. Copying candidate scripts, or trusting a SHA/hash
provided by the candidate itself, does not solve this bootstrap requirement.
No fallback is allowed. Selecting/adopting the protected launcher and permitting
its execution is a separate PM decision; this PR does not merge or self-approve it.

Normal-completion observation has been prepared with a ready/observed handshake,
outside PID namespace capture and a pinned network namespace FD. It requires the
5178 listener to exist before tests and no descendants/listener after exit 0.
The new code is syntax-checked only; live validation remains blocked by launcher
adoption. Product-browser execution remains separately unapproved.

# CI-2C acceptance boundary

This directory is an independent synthetic recruitment fixture, not the product
screen, application data layer, Auth, RLS or RPC. Passing it does not accept #28
or PR #45. Product list/detail return, responsive layout, keyboard, status and
unavailable behavior must be checked against the actual product separately.

Provisioning may reach the pinned Actions, Ubuntu package repository, public npm
and Playwright browser distribution. Runtime uses a separate loopback-only network
namespace, a bubblewrap PID/mount/IPC/UTS sandbox, a cleared environment and a
non-root UID with capabilities dropped. Only OS runtime/font files, the Node
binary, this fixture and its dependencies, Chromium, and dedicated output are
mounted. Inputs are read-only; output and private tmp/dev/proc are isolated.
The runner home, checkout outside this directory, credentials and pathname Unix
sockets are not mounted. No artifacts are uploaded.

The root verifier creates a non-secret outside sentinel and a real Unix socket.
The runtime guard must be unable to access either. Controlled file-mount and
extra-interface violations must exit 1 with ISOLATION_REFUSED before any browser
or fixture server starts. These are guard tests inside the isolated namespace,
not attempts to connect to an external service.

The timeout case uses the same launcher and guard as the browser case. Its parent,
detached child and grandchild intentionally keep running; the child listens on
loopback port 5179. The outside verifier pins the network namespace, observes the
listener before timeout, requires timeout exit 124, then verifies that no process
in the recorded PID namespace and no listener on 5179 remains. A voluntary parent
exit or guard failure cannot satisfy this case. Normal execution also checks
fixture-server termination. Any failed observation fails the job.

Synthetic browser checks use 1280x800 and 390x844, long text in list and detail,
horizontal overflow and primary-control visibility, Tab/Shift+Tab/Enter/Space,
visible focus, named consent, simulated submission, return focus and page, and
loading/empty/error/unavailable states. Unavailable is opened at the detail URL.
Screenshots remain in dedicated runner temporary output. Real assistive-technology
announcements, product/browser acceptance and all live operations remain separate.
