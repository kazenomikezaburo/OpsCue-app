#!/usr/bin/env bash
# Non-privileged data-only preflight. Validate every input before the first copy.
set -u
if [[ "$#" -ne 2 ]]; then exit 64; fi
source_root=$1
destination=$2
for directory in "$source_root" "$source_root/scripts" "$source_root/scripts/ci3"; do
  if [[ -L "$directory" || ! -d "$directory" ]]; then
    echo 'CI3_STAGE_PARENT_REJECTED' >&2
    exit 72
  fi
done
for name in validate-input.mjs validate-input.test.mjs; do
  input="$source_root/scripts/ci3/$name"
  if [[ -L "$input" || ! -f "$input" ]]; then
    echo 'CI3_STAGE_FILE_REJECTED' >&2
    exit 73
  fi
done
if [[ -L "$destination" || ! -d "$destination" ]]; then
  echo 'CI3_STAGE_DESTINATION_REJECTED' >&2
  exit 74
fi
for name in validate-input.mjs validate-input.test.mjs; do
  if ! cp -- "$source_root/scripts/ci3/$name" "$destination/$name"; then
    echo 'CI3_STAGE_COPY_FAILED' >&2
    exit 75
  fi
done
