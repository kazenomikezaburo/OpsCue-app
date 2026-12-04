import { spawn } from 'node:child_process';
import { createServer } from 'node:net';
import { readlinkSync, writeFileSync } from 'node:fs';
// Detached child and grandchild ignore TERM; no voluntary parent exit.
const child = spawn(process.execPath, ['--input-type=module', '-e', `
  import { spawn } from 'node:child_process';
  import { createServer } from 'node:net';
  import { writeFileSync } from 'node:fs';
  process.on('SIGTERM', () => {});
  spawn(process.execPath, ['-e', "process.on('SIGTERM',()=>{});setInterval(()=>{},1000)"], { detached: true, stdio: 'ignore' });
  createServer().listen(5179, '127.0.0.1', () => writeFileSync('/output/ready', 'listening'));
`], { detached: true, stdio: 'ignore' });
child.on('error', error => { throw error; });
process.on('SIGTERM', () => {});
writeFileSync('/output/pid-namespace', readlinkSync('/proc/self/ns/pid'));
writeFileSync('/output/net-namespace', readlinkSync('/proc/self/ns/net'));
setInterval(() => {}, 1000);
