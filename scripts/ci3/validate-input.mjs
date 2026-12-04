import { types } from 'node:util';

// Pure comparison only. No filesystem, network, environment, clock or executor.
const operations = new Set(['connection-check', 'migration-apply', 'auth-fixture', 'auth-rls-rpc-test']);
const bindingFields = ['version', 'approvalId', 'environmentId', 'sha', 'operation', 'actor', 'validFrom', 'validUntil', 'inputs'];
const reject = (code) => { throw new Rejection(code); };
class Rejection { constructor(code) { this.code = code; } }

function snapshot(value, depth = 0, budget = { left: 4096 }) {
  if (depth > 10 || --budget.left < 0 || types.isProxy(value)) reject('STRUCTURE');
  if (value === null || typeof value === 'boolean') return value;
  if (typeof value === 'string' && value.length <= 512) return value;
  if (typeof value === 'number' && Number.isSafeInteger(value)) return value;
  if (typeof value !== 'object' || value === null) reject('STRUCTURE');
  const array = Array.isArray(value);
  if (!array && ![Object.prototype, null].includes(Object.getPrototypeOf(value))) reject('STRUCTURE');
  if (array && value.length > 128) reject('STRUCTURE');
  const keys = Reflect.ownKeys(value);
  if (keys.length > (array ? 129 : 32)) reject('STRUCTURE');
  const result = array ? [] : Object.create(null);
  for (const key of keys) {
    if (array && key === 'length') continue;
    if (typeof key !== 'string' || ['__proto__', 'prototype', 'constructor'].includes(key) ||
        (array && !/^(0|[1-9][0-9]*)$/.test(key))) reject('STRUCTURE');
    const property = Object.getOwnPropertyDescriptor(value, key);
    if (!property || !property.enumerable || !Object.hasOwn(property, 'value')) reject('STRUCTURE');
    result[key] = snapshot(property.value, depth + 1, budget);
  }
  if (array && (result.length !== value.length || keys.length !== value.length + 1)) reject('STRUCTURE');
  return result;
}

function fields(value, names, code) {
  if (!value || Array.isArray(value) || typeof value !== 'object') reject(code);
  const keys = Object.keys(value).sort();
  const expected = [...names].sort();
  if (keys.length !== expected.length || keys.some((key, index) => key !== expected[index])) reject(code);
}
const atom = value => typeof value === 'string' && /^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/.test(value);
const hex = (value, length) => typeof value === 'string' &&
  new RegExp(`^[a-f0-9]{${length}}$`).test(value) && !/^0+$/.test(value);
function instant(value, code) {
  if (typeof value !== 'string' || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/.test(value)) reject(code);
  const time = Date.parse(value);
  if (!Number.isFinite(time) || new Date(time).toISOString() !== value) reject(code);
  return time;
}
function files(value, code) {
  if (!Array.isArray(value) || value.length === 0 || value.length > 128) reject(code);
  const paths = new Set();
  for (const item of value) {
    fields(item, ['path', 'sha256', 'entryType'], code);
    if (typeof item.path !== 'string' || item.path.length > 240 ||
        !/^[A-Za-z0-9_./-]+$/.test(item.path) ||
        item.path.split('/').some(part => !part || part === '.' || part === '..' ||
          /[. ]$/.test(part) || /^(con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|$)/i.test(part)) ||
        paths.has(item.path.toLowerCase()) || !hex(item.sha256, 64) || item.entryType !== 'regular') reject(code);
    paths.add(item.path.toLowerCase());
  }
}
function binding(value, extra, code) {
  fields(value, [...bindingFields, ...extra], code);
  if (value.version !== 1 || !atom(value.approvalId) || !atom(value.environmentId) ||
      !hex(value.sha, 40) || !operations.has(value.operation) || !atom(value.actor)) reject(code);
  instant(value.validFrom, code);
  instant(value.validUntil, code);
  if (value.validFrom >= value.validUntil) reject(code);
  files(value.inputs, code);
}
function sameInputs(left, right) {
  return left.length === right.length && left.every((item, index) =>
    ['path', 'sha256', 'entryType'].every(key => item[key] === right[index][key]));
}

/**
 * approval must come from a separately trusted PM record, never from the ticket.
 * observation and now must come from independent reviewed adapters. Their origin,
 * real file hashes, target identity and freshness are NOT authenticated here.
 * A matching result always has executionAuthorized:false; there is no executor.
 */
export function validateCi3Input(input) {
  try {
    const data = snapshot(input);
    fields(data, ['ticket', 'approval', 'observation', 'now'], 'STRUCTURE');
    const { ticket, approval, observation } = data;
    binding(ticket, ['attempt', 'previousRunId'], 'TICKET');
    binding(approval, ['status', 'retry'], 'APPROVAL');
    if (approval.status !== 'approved') reject('NOT_APPROVED');
    fields(approval.retry, ['maxAttempts', 'authorizedAttempt', 'previousRunId'], 'RETRY');
    const { maxAttempts, authorizedAttempt, previousRunId } = approval.retry;
    if (!Number.isSafeInteger(ticket.attempt) || ticket.attempt < 1 ||
        !Number.isSafeInteger(maxAttempts) || maxAttempts < 1 || maxAttempts > 10 ||
        !Number.isSafeInteger(authorizedAttempt) || authorizedAttempt < 1 ||
        ticket.attempt !== authorizedAttempt || ticket.attempt > maxAttempts ||
        ticket.previousRunId !== previousRunId) reject('RETRY');
    for (const key of bindingFields.filter(key => key !== 'inputs')) {
      if (ticket[key] !== approval[key]) reject('BINDING');
    }
    if (!sameInputs(ticket.inputs, approval.inputs)) reject('INPUTS');
    const now = instant(data.now, 'WINDOW');
    if (now < instant(approval.validFrom, 'WINDOW') || now >= instant(approval.validUntil, 'WINDOW')) reject('WINDOW');
    fields(observation, ['environmentId', 'sha', 'operation', 'actor', 'inputs', 'previousRun'], 'OBSERVATION');
    for (const key of ['environmentId', 'sha', 'operation', 'actor']) {
      if (observation[key] !== approval[key]) reject('OBSERVATION');
    }
    files(observation.inputs, 'OBSERVATION');
    if (!sameInputs(observation.inputs, approval.inputs)) reject('INPUTS');
    if (ticket.attempt === 1) {
      if (previousRunId !== null || observation.previousRun !== null) reject('RETRY');
    } else {
      if (!atom(previousRunId)) reject('RETRY');
      fields(observation.previousRun, ['id', 'result', 'cleanupConfirmed'], 'RETRY');
      if (observation.previousRun.id !== previousRunId ||
          !['failed', 'stopped'].includes(observation.previousRun.result) ||
          observation.previousRun.cleanupConfirmed !== true) reject('RETRY');
    }
    return Object.freeze({ inputsMatch: true, executionAuthorized: false, code: 'CI3_INPUTS_MATCHED' });
  } catch (error) {
    return Object.freeze({ inputsMatch: false, executionAuthorized: false,
      code: `CI3_${error instanceof Rejection ? error.code : 'STRUCTURE'}` });
  }
}
