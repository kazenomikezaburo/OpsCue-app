import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { networkInterfaces } from 'node:os';
function refuse() {
  console.error('ISOLATION_REFUSED');
  process.exit(1);
}
const interfaces = networkInterfaces();
if (process.getuid() === 0 || Object.keys(interfaces).some(name => name !== 'lo') ||
    !interfaces.lo?.some(({ address }) => address === '127.0.0.1') ||
    existsSync('/host-probe') || existsSync('/home/runner') ||
    existsSync('/run/docker.sock') || existsSync('/var/run/docker.sock')) refuse();
// These exact non-secret host paths are supplied as text, never mounted.
const paths = JSON.parse(readFileSync('/output/forbidden-paths.json', 'utf8'));
for (const path of paths) {
  try { readFileSync(path); refuse(); } catch (error) {
    if (!['ENOENT', 'EACCES'].includes(error.code)) refuse();
  }
}
writeFileSync('/output/accepted', 'guard passed');
console.log('Filesystem guard: host sentinel and Unix socket are inaccessible.');
