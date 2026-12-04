// Static design only: no IO, shell, network, privilege change or execution API.
const candidatePaths = Object.freeze(['fixture.css', 'fixture.html', 'fixture.js',
  'playwright.config.mjs', 'recruitment.spec.mjs', 'server.mjs']
  .map(name => 'tools/ci-browser-ui/' + name));
const fail = () => { throw new Error('CI_BROWSER_TRUST_BOUNDARY_REJECTED'); };
function parse(text) {
  if (typeof text !== 'string' || text.length > 32768) fail();
  return JSON.parse(text);
}
function fields(value, keys) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) fail();
  const actual = Object.keys(value).sort();
  const expected = [...keys].sort();
  if (actual.length !== expected.length || actual.some((key, i) => key !== expected[i])) fail();
}
const hex = (value, length) => typeof value === 'string' &&
  new RegExp(`^[a-f0-9]{${length}}$`).test(value) && !/^0+$/.test(value);
const repo = value => typeof value === 'string' && /^[A-Za-z0-9_-]+\/[A-Za-z0-9_.-]+$/.test(value);
function manifest(items) {
  if (!Array.isArray(items) || items.length !== candidatePaths.length) fail();
  items.forEach((item, index) => {
    fields(item, ['path', 'sha256', 'entryType']);
    if (item.path !== candidatePaths[index] || !hex(item.sha256, 64) || item.entryType !== 'regular') fail();
  });
}
function freeze(value) {
  if (value && typeof value === 'object') {
    for (const child of Object.values(value)) freeze(child);
    Object.freeze(value);
  }
  return value;
}

/**
 * Policy MUST originate in the separately protected control repository / PM ledger.
 * Context MUST be supplied by that trusted workflow, not an input or PR artifact.
 * This validates proposed bindings, not their authenticity or actual GitHub ACLs.
 * No result can authorize or start a privileged process.
 */
export function buildTrustedBrowserPlan(contextJson, policyJson, candidateJson) {
  try {
    const context = parse(contextJson), policy = parse(policyJson), candidate = parse(candidateJson);
    fields(context, ['eventName', 'repository', 'repositoryId', 'ref', 'workflowPath', 'workflowSha', 'actor']);
    fields(policy, ['controlRepository', 'controlRepositoryId', 'workflowPath', 'workflowSha', 'launcherSha',
      'actor', 'candidateRepository', 'candidateSha', 'files']);
    fields(candidate, ['repository', 'sha', 'files']);
    if (!repo(policy.controlRepository) || !repo(policy.candidateRepository) ||
        policy.candidateRepository !== 'kazenomikezaburo/OpsCue-app' ||
        policy.controlRepository.toLowerCase() === policy.candidateRepository.toLowerCase() ||
        typeof policy.controlRepositoryId !== 'string' || !/^[1-9][0-9]{0,19}$/.test(policy.controlRepositoryId) ||
        typeof policy.actor !== 'string' || !/^[A-Za-z0-9_-]{1,64}$/.test(policy.actor) ||
        policy.workflowPath !== '.github/workflows/ci-browser-protected.yml' ||
        !hex(policy.workflowSha, 40) || !hex(policy.launcherSha, 40) || !hex(policy.candidateSha, 40)) fail();
    if (context.eventName !== 'workflow_dispatch' || context.ref !== 'refs/heads/main' ||
        context.repository !== policy.controlRepository || context.repositoryId !== policy.controlRepositoryId ||
        context.workflowPath !== policy.workflowPath || context.workflowSha !== policy.workflowSha ||
        context.actor !== policy.actor || candidate.repository !== policy.candidateRepository ||
        candidate.sha !== policy.candidateSha) fail();
    manifest(policy.files);
    manifest(candidate.files);
    if (policy.files.some((file, i) => file.sha256 !== candidate.files[i].sha256)) fail();
    return freeze({ matched: true, executionAuthorized: false, adoptionRequired: true,
      workflow: { repository: policy.controlRepository, path: policy.workflowPath, sha: policy.workflowSha },
      privilegedSource: { repository: policy.controlRepository, sha: policy.launcherSha },
      candidate: { repository: candidate.repository, sha: candidate.sha, files: candidate.files },
      phases: ['trusted-workflow-context', 'trusted-provisioning', 'data-only-staging',
        'mount-network-pid-isolation', 'non-root-capability-drop', 'candidate-code', 'outside-cleanup-observation'],
      staging: { candidateCodeBeforeIsolation: false, candidatePackages: false,
        candidateLaunchScripts: false, writableInputs: false, credentials: false },
      observation: { source: 'supervisor-kernel-status-fd', candidateMarkersAreEvidence: false,
        pinNetworkNamespace: true, normal: { exit: 0, port: 5178, processesRemaining: 0, listenersRemaining: 0 },
        forced: { exit: 124, port: 5179, processesRemaining: 0, listenersRemaining: 0 },
        refuseFileBoundaryViolation: true, refuseNetworkBoundaryViolation: true } });
  } catch {
    return freeze({ matched: false, executionAuthorized: false, adoptionRequired: true,
      code: 'CI_BROWSER_TRUST_BOUNDARY_REJECTED' });
  }
}
