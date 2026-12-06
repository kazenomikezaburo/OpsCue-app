#!/usr/bin/env bash
# Synthetic Linux fixtures only. Fake cp/node record whether either was reached.
set -euo pipefail
guard=$1
scratch=$(mktemp -d "${TMPDIR:-/tmp}/ci3-preflight.XXXXXX")
mkdir "$scratch/bin"
cat > "$scratch/bin/cp" <<'SH'
#!/usr/bin/env bash
: > "$CI3_COPY_MARKER"
exec /usr/bin/cp "$@"
SH
cat > "$scratch/bin/node" <<'SH'
#!/usr/bin/env bash
: > "$CI3_NODE_MARKER"
SH
chmod 700 "$scratch/bin/cp" "$scratch/bin/node"
count=0
for scenario in regular root-link scripts-link ci3-link first-link second-link dangling-link directory fifo missing-parent missing-file; do
  case_root="$scratch/$scenario"
  mkdir -p "$case_root/source/scripts/ci3" "$case_root/output"
  printf 'synthetic module\n' > "$case_root/source/scripts/ci3/validate-input.mjs"
  printf 'synthetic tests\n' > "$case_root/source/scripts/ci3/validate-input.test.mjs"
  expected=73
  case "$scenario" in
    regular) expected=0 ;;
    root-link)
      mv "$case_root/source" "$case_root/actual"
      ln -s actual "$case_root/source"
      expected=72 ;;
    scripts-link)
      mv "$case_root/source/scripts" "$case_root/actual"
      ln -s ../actual "$case_root/source/scripts"
      expected=72 ;;
    ci3-link)
      mv "$case_root/source/scripts/ci3" "$case_root/actual"
      ln -s ../../actual "$case_root/source/scripts/ci3"
      expected=72 ;;
    first-link|second-link|dangling-link)
      name=validate-input.mjs
      if [[ "$scenario" == second-link ]]; then name=validate-input.test.mjs; fi
      mv "$case_root/source/scripts/ci3/$name" "$case_root/actual"
      target=../../../actual
      if [[ "$scenario" == dangling-link ]]; then target=../../../missing; fi
      ln -s "$target" "$case_root/source/scripts/ci3/$name" ;;
    directory|fifo|missing-file)
      rm -- "$case_root/source/scripts/ci3/validate-input.test.mjs"
      if [[ "$scenario" == directory ]]; then mkdir "$case_root/source/scripts/ci3/validate-input.test.mjs"; fi
      if [[ "$scenario" == fifo ]]; then mkfifo "$case_root/source/scripts/ci3/validate-input.test.mjs"; fi ;;
    missing-parent)
      mv "$case_root/source/scripts/ci3" "$case_root/actual"
      expected=72 ;;
  esac
  result=0
  env -i PATH="$scratch/bin:/usr/bin:/bin" CI3_COPY_MARKER="$case_root/copied" CI3_NODE_MARKER="$case_root/node-started" \
    /usr/bin/bash -u -c '
      if /usr/bin/bash "$1" "$2" "$3"; then
        node
      else
        result=$?
        exit "$result"
      fi
    ' preflight "$guard" "$case_root/source" "$case_root/output" || result=$?
  if [[ "$result" -ne "$expected" ]]; then echo "Unexpected refusal status: $scenario" >&2; exit 1; fi
  if [[ "$scenario" == regular ]]; then
    test -f "$case_root/copied"
    test -f "$case_root/node-started"
    cmp "$case_root/source/scripts/ci3/validate-input.mjs" "$case_root/output/validate-input.mjs"
    cmp "$case_root/source/scripts/ci3/validate-input.test.mjs" "$case_root/output/validate-input.test.mjs"
  else
    test ! -e "$case_root/copied"
    test ! -e "$case_root/node-started"
    test -z "$(find "$case_root/output" -mindepth 1 -print -quit)"
  fi
  printf 'Preflight verified: %s (exit %s; expected copy/Node behavior)\n' "$scenario" "$result"
  count=$((count + 1))
done
test "$count" -eq 11
echo 'CI3_PREFLIGHT_VERIFIED: 11/11; invalid inputs reach neither copy nor Node.'
