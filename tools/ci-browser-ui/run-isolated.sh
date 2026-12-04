#!/usr/bin/env bash
set -euo pipefail
node isolation-guard.mjs
node --input-type=module <<'JS'
import { networkInterfaces } from 'node:os';
import { createServer, connect } from 'node:net';
import { once } from 'node:events';
import { Resolver } from 'node:dns/promises';

const interfaces = networkInterfaces();
if (!interfaces.lo?.some(({ address }) => address === '127.0.0.1') ||
    Object.keys(interfaces).some(name => name !== 'lo')) {
  throw new Error('Expected only IPv4 loopback access');
}
function probe(host, port) {
  return new Promise((resolve, reject) => {
    const socket = connect({ host, port });
    socket.setTimeout(1000);
    socket.once('connect', () => { socket.destroy(); resolve(); });
    socket.once('timeout', () => socket.destroy(new Error('Probe timeout')));
    socket.once('error', reject);
  });
}
const server = createServer(socket => socket.end());
server.listen(0, '127.0.0.1');
await once(server, 'listening');
try {
  await probe('127.0.0.1', server.address().port);
} finally {
  server.close();
}
for (const address of ['192.0.2.1', '2001:db8::1']) {
  try {
    await probe(address, 443);
  } catch (error) {
    if (['ENETUNREACH', 'EHOSTUNREACH'].includes(error.code)) continue;
    throw error;
  }
  throw new Error('Unexpected external route');
}
const dns = new Resolver({ timeout: 500, tries: 1 });
dns.setServers(['192.0.2.53']);
try {
  await dns.resolve4('opscue-ci.invalid');
  throw new Error('Unexpected DNS reachability');
} catch (error) {
  if (!['ECONNREFUSED', 'ETIMEOUT'].includes(error.code)) throw error;
}
console.log('Isolation verified: loopback works; no external IPv4, IPv6 or DNS route.');
JS

if [[ "$CI_BROWSER_MODE" == timeout ]]; then
  exec node timeout-probe.mjs
fi
test "$CI_BROWSER_MODE" = browser
touch /output/browser-started
node server.mjs &
server_pid=$!
stop_server() {
  kill "$server_pid" 2>/dev/null || true
  wait "$server_pid" 2>/dev/null || true
}
trap stop_server EXIT
node --input-type=module <<'JS'
const url = 'http://127.0.0.1:5178/worker/recruitment';
for (let attempt = 0; attempt < 30; attempt++) {
  try {
    const response = await fetch(url, { signal: AbortSignal.timeout(250) });
    if (response.ok) process.exit(0);
  } catch {}
  await new Promise(resolve => setTimeout(resolve, 100));
}
throw new Error('Fixture server failed its loopback readiness check');
JS
# Handshake prevents a fast browser run from ending before outside observation.
node --input-type=module <<'JS'
import { readlinkSync, writeFileSync } from 'node:fs';
writeFileSync('/output/pid-namespace', readlinkSync('/proc/self/ns/pid'));
writeFileSync('/output/net-namespace', readlinkSync('/proc/self/ns/net'));
writeFileSync('/output/ready', 'fixture listener ready');
JS
observed=false
for attempt in {1..100}; do
  if [[ -f /output/observed ]]; then observed=true; break; fi
  sleep .1
done
test "$observed" = true
node node_modules/@playwright/test/cli.js test --config playwright.config.mjs
stop_server
trap - EXIT
if kill -0 "$server_pid" 2>/dev/null; then
  echo 'Fixture server still running.' >&2
  exit 1
fi
echo 'Fixture server exited; PID namespace exit reaps any remaining descendants.'
