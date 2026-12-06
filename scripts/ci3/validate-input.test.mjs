import test from 'node:test';
import assert from 'node:assert/strict';
import { validateCi3Input } from './validate-input.mjs';

function fixture() {
  const common = { version: 1, approvalId: 'SYNTHETIC-APPROVAL-1', environmentId: 'synthetic-validation',
    sha: 'a'.repeat(40), operation: 'migration-apply', actor: 'synthetic-backend',
    validFrom: '2026-12-05T00:00:00.000Z', validUntil: '2026-12-05T01:00:00.000Z',
    inputs: [{ path: 'synthetic/001.sql', sha256: 'b'.repeat(64), entryType: 'regular' },
      { path: 'synthetic/002.sql', sha256: 'c'.repeat(64), entryType: 'regular' }] };
  return { ticket: { ...structuredClone(common), attempt: 1, previousRunId: null },
    approval: { ...structuredClone(common), status: 'approved',
      retry: { maxAttempts: 1, authorizedAttempt: 1, previousRunId: null } },
    observation: { environmentId: common.environmentId, sha: common.sha, operation: common.operation,
      actor: common.actor, inputs: structuredClone(common.inputs), previousRun: null },
    now: '2026-12-05T00:30:00.000Z' };
}
test('matching synthetic input is immutable and NEVER execution permission', () => {
  const data = fixture();
  const before = structuredClone(data);
  const result = validateCi3Input(data);
  assert.deepEqual(result, { inputsMatch: true, executionAuthorized: false, code: 'CI3_INPUTS_MATCHED' });
  assert.ok(Object.isFrozen(result));
  assert.deepEqual(data, before);
});
const cases = [
  ['missing approval', d => { delete d.approval; }],
  ['unknown root field', d => { d.secret = 'synthetic-only'; }],
  ['unknown ticket field', d => { d.ticket.execute = true; }],
  ['wrong version', d => { d.ticket.version = 2; }],
  ['pending approval', d => { d.approval.status = 'pending'; }],
  ['revoked approval', d => { d.approval.status = 'revoked'; }],
  ['different approval id', d => { d.ticket.approvalId = 'SYNTHETIC-OTHER'; }],
  ['abbreviated SHA', d => { d.ticket.sha = 'a'.repeat(7); }],
  ['uppercase SHA', d => { d.ticket.sha = 'A'.repeat(40); }],
  ['zero SHA', d => { d.ticket.sha = '0'.repeat(40); }],
  ['different full SHA', d => { d.ticket.sha = 'd'.repeat(40); }],
  ['short hash', d => { d.ticket.inputs[0].sha256 = 'b'.repeat(12); }],
  ['zero hash', d => { d.ticket.inputs[0].sha256 = '0'.repeat(64); }],
  ['changed hash', d => { d.ticket.inputs[0].sha256 = 'd'.repeat(64); }],
  ['reordered inputs', d => { d.ticket.inputs.reverse(); }],
  ['missing input', d => { d.observation.inputs.pop(); }],
  ['empty inputs', d => { d.ticket.inputs = []; }],
  ['duplicate inputs', d => { d.ticket.inputs.push(structuredClone(d.ticket.inputs[0])); }],
  ['case duplicate path', d => { d.ticket.inputs[1].path = 'SYNTHETIC/001.sql'; }],
  ['symlink', d => { d.observation.inputs[0].entryType = 'symlink'; }],
  ['unknown operation', d => { d.ticket.operation = 'reset'; }],
  ['unapproved valid operation', d => { d.ticket.operation = 'auth-fixture'; }],
  ['different environment', d => { d.observation.environmentId = 'synthetic-other'; }],
  ['different actor', d => { d.observation.actor = 'synthetic-other'; }],
  ['missing observation', d => { d.observation = null; }],
  ['before window', d => { d.now = '2026-12-04T23:59:59.999Z'; }],
  ['at expiry', d => { d.now = d.approval.validUntil; }],
  ['expired', d => { d.now = '2026-12-06T00:00:00.000Z'; }],
  ['changed expiry', d => { d.ticket.validUntil = '2026-12-06T00:00:00.000Z'; }],
  ['invalid calendar date', d => { d.now = '2026-02-30T00:00:00.000Z'; }],
  ['non UTC timestamp', d => { d.now = '2026-12-05T09:30:00+09:00'; }],
  ['zero attempt', d => { d.ticket.attempt = 0; }],
  ['unapproved rerun', d => { d.ticket.attempt = 2; }],
  ['initial run with previous id', d => { d.ticket.previousRunId = 'SYNTHETIC-RUN-1'; }],
  ['sparse array', d => { delete d.ticket.inputs[0]; }],
  ['function value', d => { d.ticket.actor = () => 'synthetic'; }],
  ['cyclic input', d => { d.extra = d; }],
  ['oversized array', d => { d.ticket.inputs = Array(129).fill(null); }],
];
for (const path of ['../001.sql', '/tmp/001.sql', 'C:/001.sql', 'a\\001.sql', 'a//001.sql',
  'a/./001.sql', 'a/%2e%2e/001.sql', 'a/NUL.sql', 'a/001.sql.']) {
  cases.push(['unsafe path ' + path, d => { d.ticket.inputs[0].path = path; }]);
}
for (const [name, mutate] of cases) test('reject: ' + name, () => {
  const data = fixture(); mutate(data);
  const result = validateCi3Input(data);
  assert.equal(result.inputsMatch, false);
  assert.equal(result.executionAuthorized, false);
  assert.match(result.code, /^CI3_/);
  assert.deepEqual(Object.keys(result).sort(), ['code', 'executionAuthorized', 'inputsMatch']);
});
function retryFixture() {
  const data = fixture();
  data.ticket.attempt = 2;
  data.ticket.previousRunId = 'SYNTHETIC-RUN-1';
  data.approval.retry = { maxAttempts: 2, authorizedAttempt: 2, previousRunId: 'SYNTHETIC-RUN-1' };
  data.observation.previousRun = { id: 'SYNTHETIC-RUN-1', result: 'failed', cleanupConfirmed: true };
  return data;
}
test('explicitly approved clean retry matches, still cannot execute', () => {
  const result = validateCi3Input(retryFixture());
  assert.equal(result.inputsMatch, true);
  assert.equal(result.executionAuthorized, false);
});
for (const [name, mutate] of [
  ['unknown result', d => { d.observation.previousRun.result = 'unknown'; }],
  ['already succeeded', d => { d.observation.previousRun.result = 'success'; }],
  ['cleanup unconfirmed', d => { d.observation.previousRun.cleanupConfirmed = false; }],
  ['different previous run', d => { d.observation.previousRun.id = 'SYNTHETIC-OTHER'; }],
  ['max attempts exceeded', d => { d.approval.retry.maxAttempts = 1; }],
  ['missing previous evidence', d => { d.observation.previousRun = null; }],
]) test('reject retry: ' + name, () => {
  const data = retryFixture(); mutate(data);
  assert.equal(validateCi3Input(data).inputsMatch, false);
});
test('getters and proxy traps never execute', () => {
  let called = false;
  const data = fixture();
  Object.defineProperty(data.ticket, 'actor', { enumerable: true, get() { called = true; throw Error('synthetic'); } });
  assert.equal(validateCi3Input(data).inputsMatch, false);
  assert.equal(called, false);
  const proxy = new Proxy({}, { getPrototypeOf() { called = true; throw Error('synthetic'); } });
  assert.equal(validateCi3Input(proxy).inputsMatch, false);
  assert.equal(called, false);
});
