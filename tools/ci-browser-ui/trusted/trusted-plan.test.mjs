import test from 'node:test';
import assert from 'node:assert/strict';
import { buildTrustedBrowserPlan } from './trusted-plan.mjs';
function fixture() {
  const files = ['fixture.css', 'fixture.html', 'fixture.js', 'playwright.config.mjs', 'recruitment.spec.mjs', 'server.mjs']
    .map(name => ({ path: 'tools/ci-browser-ui/' + name, sha256: 'd'.repeat(64), entryType: 'regular' }));
  const policy = { controlRepository: 'synthetic-owner/ci-control', controlRepositoryId: '12345',
    workflowPath: '.github/workflows/ci-browser-protected.yml', workflowSha: 'a'.repeat(40),
    launcherSha: 'b'.repeat(40), actor: 'synthetic-pm', candidateRepository: 'kazenomikezaburo/OpsCue-app',
    candidateSha: 'c'.repeat(40), files: structuredClone(files) };
  return { policy, context: { eventName: 'workflow_dispatch', repository: policy.controlRepository,
    repositoryId: policy.controlRepositoryId, ref: 'refs/heads/main', workflowPath: policy.workflowPath,
    workflowSha: policy.workflowSha, actor: policy.actor },
  candidate: { repository: policy.candidateRepository, sha: policy.candidateSha, files } };
}
function run(data) {
  return buildTrustedBrowserPlan(JSON.stringify(data.context), JSON.stringify(data.policy), JSON.stringify(data.candidate));
}
test('static binding matches but cannot adopt or execute; supervision is outside candidate code', () => {
  const result = run(fixture());
  assert.equal(result.matched, true);
  assert.equal(result.executionAuthorized, false);
  assert.equal(result.adoptionRequired, true);
  assert.ok(Object.isFrozen(result.observation.normal));
  assert.equal(result.staging.candidateCodeBeforeIsolation, false);
  assert.equal(result.observation.candidateMarkersAreEvidence, false);
  assert.equal(result.observation.normal.listenersRemaining, 0);
  assert.equal(result.observation.forced.exit, 124);
});
for (const [name, mutate] of [
  ['PR workflow', d => { d.context.eventName = 'pull_request'; }],
  ['PR target workflow', d => { d.context.eventName = 'pull_request_target'; }],
  ['candidate repository workflow', d => { d.context.repository = d.policy.candidateRepository; }],
  ['same control and product repository', d => { d.policy.controlRepository = d.policy.candidateRepository; d.context.repository = d.policy.controlRepository; }],
  ['feature ref', d => { d.context.ref = 'refs/heads/candidate'; }],
  ['wrong repository ID', d => { d.context.repositoryId = '99999'; }],
  ['wrong workflow path', d => { d.context.workflowPath = '.github/workflows/candidate.yml'; }],
  ['wrong workflow SHA', d => { d.context.workflowSha = 'e'.repeat(40); }],
  ['short launcher SHA', d => { d.policy.launcherSha = 'b'.repeat(7); }],
  ['unset launcher SHA', d => { d.policy.launcherSha = '0'.repeat(40); }],
  ['wrong actor', d => { d.context.actor = 'synthetic-other'; }],
  ['different candidate SHA', d => { d.candidate.sha = 'f'.repeat(40); }],
  ['different candidate repository', d => { d.candidate.repository = 'synthetic-owner/other'; }],
  ['candidate hash change', d => { d.candidate.files[0].sha256 = 'e'.repeat(64); }],
  ['candidate launcher injection', d => { d.candidate.files[0].path = 'tools/ci-browser-ui/launch-sandbox.sh'; }],
  ['candidate package injection', d => { d.candidate.files[0].path = 'tools/ci-browser-ui/package.json'; }],
  ['linked input', d => { d.candidate.files[0].entryType = 'symlink'; }],
  ['extra arbitrary command', d => { d.candidate.command = 'synthetic-only'; }],
  ['reordered files', d => { d.candidate.files.reverse(); }],
  ['missing file', d => { d.candidate.files.pop(); }],
]) test('reject: ' + name, () => {
  const data = fixture(); mutate(data); const result = run(data);
  assert.equal(result.matched, false); assert.equal(result.executionAuthorized, false);
});
test('malformed or oversized serialized data is rejected without echoing it', () => {
  for (const text of ['{', 'x'.repeat(32769), null]) {
    assert.equal(buildTrustedBrowserPlan(text, '{}', '{}').matched, false);
  }
});
