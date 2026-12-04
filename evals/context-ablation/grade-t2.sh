#!/usr/bin/env bash
# Scores one T2 run (PREREGISTRATION.md): its suite on the original wasm
# (the gate), then on each planted bug's build.
#   grade-t2.sh <out dir> <slot|path to a contract-tests dir>
#     -> <out>/grade/<name>.json
set -uo pipefail
out=$(cd "${1:?out dir}" && pwd); slot=${2:?slot}
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out/grade"
if [ -d "$slot/tests" ]; then # a bare contract-tests dir (the oracle)
  name=oracle; g="$out/grade/oracle"; rm -rf "$g"; mkdir -p "$g"
  cp -R "$out/t2-A-r1/." "$g/"; rm -rf "$g/contract-tests"; cp -R "$slot" "$g/contract-tests"
  rm -rf "$g/contract-tests/target"
else
  name=$slot; g="$out/grade/$slot"; rm -rf "$g"; cp -R "$out/$slot" "$g"
  # The contract and the simulator as given, whatever the run did to them.
  ( cd "$g" && base=$(git rev-list --max-parents=0 HEAD) &&
    rm -rf contract near-contract-sim && git checkout -q "$base" -- contract near-contract-sim )
fi
log="$out/grade/$name.log"; : > "$log"
cd "$g/contract-tests" || exit 1
ids=$(python3 -I -c "import importlib.util as u,sys;s=u.spec_from_file_location('m',sys.argv[1]);m=u.module_from_spec(s);s.loader.exec_module(m);print(' '.join(x[0] for x in m.MUTANTS))" "$here/t2/mutants.py")
results=()
for id in original $ids; do
  cp "$here/t2/wasm/$id.wasm" tests/res/desk.wasm
  echo "== $id" >> "$log"
  if timeout 1800 cargo test >> "$log" 2>&1; then r=pass; else r=fail; fi
  results+=("\"$id\":\"$r\"")
  echo "$id $r"
done
cp "$here/t2/wasm/original.wasm" tests/res/desk.wasm
( IFS=,; printf '{"slot":"%s",%s}\n' "$name" "${results[*]}" ) > "$out/grade/$name.json"
cat "$out/grade/$name.json"
