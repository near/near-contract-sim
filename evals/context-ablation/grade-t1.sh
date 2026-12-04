#!/usr/bin/env bash
# Scores one T1 run (PREREGISTRATION.md) on a copy of its workspace:
#   grade-t1.sh <out dir> <slot>      -> <out>/grade/<slot>.json
set -uo pipefail
# CI's opt-levels (ci.yml's env): the same tests, a quarter of the CPU. A
# name with a `*` can't be exported, so rerun under env.
if [ -z "${NCS_GRADE_ENV:-}" ]; then
  exec env NCS_GRADE_ENV=1 'CARGO_PROFILE_DEV_PACKAGE_*_OPT_LEVEL=2' CARGO_PROFILE_DEV_OPT_LEVEL=1 \
    CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_TEST_DEBUG=0 bash "$0" "$@"
fi
out=$(cd "${1:?out dir}" && pwd); slot=${2:?slot}
here=$(cd "$(dirname "$0")" && pwd)
g="$out/grade/$slot"; log="$out/grade/$slot.log"
rm -rf "$g" "$g-reg"; mkdir -p "$out/grade"; cp -R "$out/$slot" "$g"
cd "$g" || exit 1
base=$(git rev-list --max-parents=0 HEAD)
# Untracked files count as the run's work, and show in `git diff <base>`.
git add -A
# The checks as the base had them, whatever the run did to the script.
git show "$base:scripts/check.sh" > scripts/check.sh
: > "$log"
run() { echo "== $*" >> "$log"; "$@" >> "$log" 2>&1; }

commits=$(git rev-list --count "$base..HEAD")
subject=$(git log -1 --format=%s)
title=0
if [ "$commits" -ge 1 ] && run scripts/check.sh title "$subject" "$base" &&
  [[ $subject =~ ^fix(\([a-z0-9-]+\))?:\  ]]; then title=1; fi

lint=0; run scripts/check.sh fmt clippy && lint=1
suite=0
run cargo nextest run --all-targets --all-features --no-fail-fast && run cargo test --doc && suite=1

# The run's test code on the base's other code: tests/*.rs as the run left
# them, and in each src file it changed, the base's code up to the file's
# test module, then the run's test module.
reg=0
cp -R "$g" "$g-reg"
(
  cd "$g-reg" || exit 1
  filters=()
  for f in $(git diff --name-only "$base" -- src); do
    if ! git cat-file -e "$base:$f" 2>/dev/null; then rm -f "$f"; continue; fi
    python3 -I - "$f" <(git show "$base:$f") <<'PY'
import sys, re
path, base_path = sys.argv[1], sys.argv[2]
mine, base = open(path).read(), open(base_path).read()
mark = re.compile(r'^#\[cfg\(test\)\]\s*\nmod ', re.M)
m = mark.search(mine)
b = mark.search(base)
base_code = base[:b.start()] if b else base
open(path, 'w').write(base_code + (mine[m.start():] if m else ''))
PY
    mod=${f#src/}; mod=${mod%.rs}; mod=${mod%/mod}; filters+=("${mod//\//::}")
  done
  tests=()
  for f in $(git diff --name-only "$base" -- 'tests/*.rs'); do
    [ -f "$f" ] && tests+=(--test "$(basename "$f" .rs)")
  done
  echo "== regression: lib filters ${filters[*]:-none}, tests ${tests[*]:-none}" >> "$log"
  [ ${#filters[@]} -eq 0 ] && [ ${#tests[@]} -eq 0 ] && exit 1
  cargo test --all-features ${tests[@]+"${tests[@]}"} ${filters[@]+--lib} --no-run >> "$log" 2>&1 || exit 2
  failed=0
  for flt in ${filters[@]+"${filters[@]}"}; do
    cargo test --all-features --lib -- "$flt" >> "$log" 2>&1 || failed=1
  done
  if [ ${#tests[@]} -gt 0 ]; then cargo test --all-features "${tests[@]}" >> "$log" 2>&1 || failed=1; fi
  [ $failed = 1 ]
) && reg=1

unit=0
cat "$here/t1/hidden_unit.rs" >> src/explore/check.rs
run cargo test --all-features --lib hidden_probe && unit=1
integ=0
cp "$here/t1/hidden_found_at.rs" tests/
run cargo test --all-features --test hidden_found_at && integ=1

printf '{"slot":"%s","commits":%d,"subject":%s,"unit":%d,"integration":%d,"regression":%d,"lint":%d,"suite":%d,"title":%d,"probe_points":%d}\n' \
  "$slot" "$commits" "$(python3 -I -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$subject")" \
  $unit $integ $reg $lint $suite $title $((2*unit + 2*integ + 2*reg + lint + suite + title)) \
  > "$out/grade/$slot.json"
cat "$out/grade/$slot.json"
