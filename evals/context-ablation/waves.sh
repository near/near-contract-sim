#!/usr/bin/env bash
# Runs every replicate: wave r runs t1-{A,B,C}-r<r> and t2-{A,B,C}-r<r> at
# once, so load and time of day fall on every arm alike.
#   waves.sh <out dir> [first wave]
set -uo pipefail
out=$(cd "${1:?out dir}" && pwd); first=${2:-1}
here=$(cd "$(dirname "$0")" && pwd)
for r in $(seq "$first" 3); do
  echo "wave $r start $(date +%T)"
  for t in t1 t2; do for a in A B C; do
    "$here/run.sh" "$out" "$t-$a-r$r" &
  done; done
  wait
  echo "wave $r done $(date +%T)"
done
