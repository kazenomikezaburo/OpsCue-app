#!/usr/bin/env bash
# Called only by the root verifier, in a fresh network namespace.
set -euo pipefail
source_dir=$1 browsers=$2 output=$3 node_binary=$4 run_uid=$5 run_gid=$6 mode=$7
ip link set dev lo up
if [[ "$mode" == network-refusal ]]; then
  ip link add forbidden0 type veth peer name forbidden1
  ip address add 192.0.2.2/32 dev forbidden0
  ip link set forbidden0 up
  ip link set forbidden1 up
fi
extra=()
if [[ "$mode" == file-refusal ]]; then
  extra=(--ro-bind "$output/host-file" /host-probe)
fi
exec bwrap --unshare-pid --unshare-ipc --unshare-uts --new-session --die-with-parent \
  --cap-drop ALL --cap-add CAP_SETUID --cap-add CAP_SETGID --cap-add CAP_SETPCAP --clearenv \
  --ro-bind /usr /usr --ro-bind /lib /lib --ro-bind /lib64 /lib64 \
  --symlink usr/bin /bin --symlink usr/sbin /sbin \
  --dir /runtime --ro-bind "$node_binary" /runtime/node \
  --dir /etc --ro-bind /etc/fonts /etc/fonts \
  --proc /proc --dev /dev --perms 1777 --tmpfs /tmp --dir /home \
  --ro-bind "$source_dir" /work --ro-bind "$browsers" /browsers \
  --bind "$output" /output "${extra[@]}" --chdir /work \
  --setenv PATH /runtime:/usr/bin:/bin --setenv HOME /tmp \
  --setenv TMPDIR /tmp --setenv CI true --setenv PLAYWRIGHT_BROWSERS_PATH /browsers \
  --setenv CI_BROWSER_EVIDENCE /output/evidence --setenv CI_BROWSER_MODE "$mode" \
  setpriv --reuid "$run_uid" --regid "$run_gid" --clear-groups --bounding-set=-all --inh-caps=-all --ambient-caps=-all --no-new-privs -- bash -e run-isolated.sh
