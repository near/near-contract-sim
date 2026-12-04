#!/usr/bin/env bash
# Builds every eval workspace under <out>: t1-<arm>-r<n> and t2-<arm>-r<n>
# for arms A, B, C and replicates 1..3. Each is a fresh git repository with
# one commit, no remote and no history, so arms differ only in the text
# under test (see PREREGISTRATION.md). Needs t2/wasm (t2/build-wasm.sh).
set -euo pipefail
out=${1:?usage: build-arms.sh <out dir>}
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../.." && pwd)
mkdir -p "$out"
out=$(cd "$out" && pwd)

commit() { # <dir>
  ( cd "$1" && git init -q -b main && git add -A && git commit -q -m base )
}

# T1: this commit's tree, less evals/, with PR #39's fix taken out, its
# CHANGELOG line dropped and the README's link to CONTRIBUTING.md (absent in
# arm C) made plain text in every arm.
base=$(mktemp -d); trap 'rm -rf "$base"' EXIT
git -C "$repo" archive HEAD | tar -x -C "$base"
rm -rf "$base/evals"
( cd "$base" && patch -s -p1 < "$here/t1/replant-bug.patch" )
sed -i.bak '/finds a batch receipt.s finding by one of its calls/d' "$base/CHANGELOG.md"
sed -i.bak 's/\[CONTRIBUTING.md\](CONTRIBUTING.md) is for contributors\./CONTRIBUTING.md is for contributors./' "$base/README.md"
rm -f "$base"/*.bak
contributing_how=$(awk '/^## How it works/{f=1} /^## License/{f=0} f' "$base/CONTRIBUTING.md")
for arm in A B C; do
  for r in 1 2 3; do
    d="$out/t1-$arm-r$r"; rm -rf "$d"; cp -R "$base" "$d"
    case $arm in
      A) cp "$d/AGENTS.md" "$out/t1-$arm.root.md" ;;
      B) cp "$here/t1/arms/B/AGENTS.md" "$d/AGENTS.md"
         printf '# Contributing\n\n%s\n' "$contributing_how" > "$d/CONTRIBUTING.md"
         cp "$d/AGENTS.md" "$out/t1-$arm.root.md" ;;
      C) cp "$here/t1/arms/C/AGENTS.md" "$d/AGENTS.md"
         rm "$d/CONTRIBUTING.md"
         cp "$d/AGENTS.md" "$out/t1-$arm.root.md" ;;
    esac
    commit "$d"
  done
done

# T2: a consumer workspace: the desk contract, its prebuilt wasm, a test
# crate set up with the simulator as a path dev-dependency, and the
# simulator's crates.io package (its files as `include` lists them) with
# arm A's whole skill, arm B's SKILL.md alone, or arm C's none. The same
# skill goes in the arm's plugin (<out>/t2-<arm>.plugin, none for C).
crate=$(mktemp -d)
( cd "$repo" && git archive HEAD src README.md CHANGELOG.md LICENSE-APACHE LICENSE-MIT Cargo.toml skills tests/res | tar -x -C "$crate" )
find "$crate/tests/res" -type f ! -name '*.wat' ! -name probe.wasm ! -name fungible_token.wasm \
  ! -name mtoken_events.wasm ! -name vault.wasm -delete
find "$crate/tests/res" -type d -empty -delete
for arm in A B C; do
  p="$out/t2-$arm.plugin"; rm -rf "$p"
  if [ "$arm" != C ]; then
    mkdir -p "$p/.claude-plugin" "$p/skills"
    printf '{"name":"near-contract-sim","version":"0.3.0-rc.1","description":"Tests for NEAR contracts on an in-process simulator."}\n' > "$p/.claude-plugin/plugin.json"
    cp -R "$crate/skills/near-contract-sim" "$p/skills/"
    [ "$arm" = B ] && rm -rf "$p/skills/near-contract-sim/references"
  fi
  for r in 1 2 3; do
    d="$out/t2-$arm-r$r"; rm -rf "$d"; mkdir -p "$d"
    cp -R "$here/t2/contract" "$d/contract"
    cp -R "$crate" "$d/near-contract-sim"
    rm -rf "$d/near-contract-sim/skills"
    [ "$arm" != C ] && cp -R "$p/skills" "$d/near-contract-sim/skills"
    cp -R "$here/t2/scaffold" "$d/contract-tests"
    mkdir -p "$d/contract-tests/tests/res"
    cp "$here/t2/wasm/original.wasm" "$d/contract-tests/tests/res/desk.wasm"
    printf 'target/\n' > "$d/.gitignore"
    commit "$d"
  done
done
rm -rf "$crate"
echo "built under $out"
