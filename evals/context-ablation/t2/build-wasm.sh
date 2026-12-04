#!/usr/bin/env bash
# Builds the desk contract and each planted bug (mutants.py) to wasm/<id>.wasm
# (needs cargo-near 0.22). The remap keeps the build machine's paths out.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$here/wasm"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
cp -r "$here/contract" "$work/desk"
flags="RUSTFLAGS=-C link-arg=-s --remap-path-prefix=$HOME=/build --remap-path-prefix=$HOME/.cargo/registry/src=/cargo --remap-path-prefix=$work=/build"
ids=$(python3 -I -c "import importlib.util as u,sys;s=u.spec_from_file_location('m',sys.argv[1]);m=u.module_from_spec(s);s.loader.exec_module(m);print(' '.join(x[0] for x in m.MUTANTS))" "$here/mutants.py")
for id in original $ids; do
  cp "$here/contract/src/lib.rs" "$work/desk/src/lib.rs"
  if [ "$id" != original ]; then
    python3 -I - "$here/mutants.py" "$id" "$work/desk/src/lib.rs" <<'PY'
import importlib.util as u, sys, pathlib
s=u.spec_from_file_location('m',sys.argv[1]); m=u.module_from_spec(s); s.loader.exec_module(m)
(_,_,old,new),=[x for x in m.MUTANTS if x[0]==sys.argv[2]]
p=pathlib.Path(sys.argv[3]); t=p.read_text(); assert t.count(old)==1, sys.argv[2]; p.write_text(t.replace(old,new))
PY
  fi
  ( cd "$work/desk" && cargo near build non-reproducible-wasm --no-abi --locked --env "$flags" --out-dir "$work/out" >/dev/null 2>&1 ) || { echo "build failed: $id"; exit 1; }
  mv "$work/out/desk.wasm" "$here/wasm/$id.wasm"
  echo "built $id $(shasum -a 256 "$here/wasm/$id.wasm" | cut -c1-12)"
done
