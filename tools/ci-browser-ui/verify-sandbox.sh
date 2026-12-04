#!/usr/bin/env bash
set -euo pipefail
test "$(id -u)" -eq 0
source_dir=$1 browsers=$2 scratch=$3 node_binary=$4 run_uid=$5 run_gid=$6
test "$run_uid" -ne 0
host_home=$scratch/host-home
mkdir "$host_home"
printf 'non-secret host sentinel\n' > "$host_home/sentinel"
# A real pathname Unix listener outside the allowlisted mounts.
"$node_binary" --input-type=module -e '
  import { createServer } from "node:net";
  createServer().listen(process.argv[1]);
' "$host_home/socket" &
socket_pid=$!
cleanup() {
  if [[ -n "${timeout_pid:-}" ]]; then
    kill "$timeout_pid" 2>/dev/null || true
    wait "$timeout_pid" 2>/dev/null || true
  fi
  kill "$socket_pid" 2>/dev/null || true
  wait "$socket_pid" 2>/dev/null || true
}
trap cleanup EXIT
trap 'echo "Sandbox verification failed at line $LINENO"; for log in "$scratch"/*.log; do [[ ! -f "$log" ]] || tail -n 30 "$log"; done' ERR
for attempt in {1..50}; do
  [[ -S "$host_home/socket" ]] && break
  sleep .1
done
test -S "$host_home/socket"
run_case() {
  local mode=$1 limit=$2 output=$scratch/$1
  mkdir "$output"
  printf 'non-secret canary\n' > "$output/host-file"
  "$node_binary" -e 'require("node:fs").writeFileSync(process.argv[1], JSON.stringify(process.argv.slice(2)))' \
    "$output/forbidden-paths.json" "$host_home/sentinel" "$host_home/socket"
  # Only dedicated output is writable; source and browser inputs are read-only.
  chown -R "$run_uid:$run_gid" "$output"
  timeout --signal=TERM --kill-after=5s "$limit" \
    unshare --net --fork --kill-child=SIGKILL -- \
    bash "$source_dir/launch-sandbox.sh" "$source_dir" "$browsers" "$output" \
      "$node_binary" "$run_uid" "$run_gid" "$mode"
}
for mode in file-refusal network-refusal; do
  result=0
  run_case "$mode" 30s > "$scratch/$mode.log" 2>&1 || result=$?
  test "$result" -eq 1
  reason=FILE_BOUNDARY
  [[ "$mode" != network-refusal ]] || reason=NETWORK_BOUNDARY
  grep -q "ISOLATION_REFUSED: $reason" "$scratch/$mode.log"
  test ! -e "$scratch/$mode/accepted"
  test ! -e "$scratch/$mode/browser-started"
  printf 'Isolation violation refused before execution: %s\n' "$mode"
done
# Exact same launcher, privileges, mounts and guard as the browser run.
run_case timeout 12s > "$scratch/timeout.log" 2>&1 &
timeout_pid=$!
for attempt in {1..80}; do
  [[ -f "$scratch/timeout/ready" ]] && break
  sleep .1
done
test -f "$scratch/timeout/ready"
pid_namespace=$(cat "$scratch/timeout/pid-namespace")
net_namespace=$(cat "$scratch/timeout/net-namespace")
host_processes() {
  local entry
  for entry in /proc/[0-9]*/ns/pid; do
    if [[ "$(readlink "$entry" 2>/dev/null || true)" == "$pid_namespace" ]]; then
      printf '%s\n' "${entry%/ns/pid}"
    fi
  done
}
mapfile -t processes < <(host_processes)
test "${#processes[@]}" -ge 3
test "$(readlink "${processes[0]}/ns/net")" = "$net_namespace"
# Pin the network namespace from outside so listener disappearance can be measured.
exec {net_fd}< "${processes[0]}/ns/net"
nsenter --net="/proc/$$/fd/$net_fd" ss -ltn | grep -q ':5179 '
result=0
wait "$timeout_pid" || result=$?
unset timeout_pid
test "$result" -eq 124
for attempt in {1..50}; do
  [[ -z "$(host_processes)" ]] && break
  sleep .1
done
test -z "$(host_processes)"
if nsenter --net="/proc/$$/fd/$net_fd" ss -ltn | grep -q ':5179 '; then
  echo 'Timeout listener survived' >&2
  exit 1
fi
exec {net_fd}<&-
echo 'Forced timeout exit 124; all namespace descendants and listener gone (outside observation).'
# Normal completion must satisfy the same outside observation, on port 5178.
run_case browser 180s > "$scratch/browser.log" 2>&1 &
timeout_pid=$!
for attempt in {1..100}; do
  [[ -f "$scratch/browser/ready" ]] && break
  sleep .1
done
test -f "$scratch/browser/ready"
pid_namespace=$(cat "$scratch/browser/pid-namespace")
net_namespace=$(cat "$scratch/browser/net-namespace")
mapfile -t processes < <(host_processes)
test "${#processes[@]}" -ge 3
test "$(readlink "${processes[0]}/ns/net")" = "$net_namespace"
exec {net_fd}< "${processes[0]}/ns/net"
nsenter --net="/proc/$$/fd/$net_fd" ss -ltn | grep -q ':5178 '
touch "$scratch/browser/observed"
result=0
wait "$timeout_pid" || result=$?
unset timeout_pid
cat "$scratch/browser.log"
test "$result" -eq 0
test -f "$scratch/browser/browser-started"
for attempt in {1..50}; do
  [[ -z "$(host_processes)" ]] && break
  sleep .1
done
test -z "$(host_processes)"
if nsenter --net="/proc/$$/fd/$net_fd" ss -ltn | grep -q ':5178 '; then
  echo 'Normal completion listener survived' >&2
  exit 1
fi
exec {net_fd}<&-
echo 'Normal completion: all namespace descendants and listener gone (outside observation).'
