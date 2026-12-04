#!/usr/bin/env bash
# The checks CI runs, by name. With no name, all of them but `title`.
#
#   scripts/check.sh                  everything below except title
#   scripts/check.sh fmt clippy       some of them
#   scripts/check.sh title "<pull request title>" [<base ref>]
#
# CI calls this script, so a check that passes here passes there. The
# differential test against a sandbox and the 128-case property run are
# CI-only (.github/workflows/ci.yml).
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  printf 'error: %s\n' "$@" >&2
  exit 1
}

# The tools the other checks need, each with how to install it.
check_setup() {
  local toolchain missing=()
  toolchain=$(sed -n 's/^channel = "\(.*\)"/\1/p' rust-toolchain.toml)
  rustup target list --installed --toolchain "$toolchain" 2>/dev/null | grep -qx wasm32-unknown-unknown ||
    missing+=("Rust $toolchain with wasm32 (the fixtures): rustup toolchain install $toolchain --target wasm32-unknown-unknown")
  cargo near --version 2>/dev/null | grep -q ' 0\.22\.' ||
    missing+=("cargo-near 0.22 (fixtures, the consumer check): curl --proto '=https' --tlsv1.2 -LsSf https://github.com/near/cargo-near/releases/download/cargo-near-v0.22.0/cargo-near-installer.sh | sh")
  command -v python3 >/dev/null ||
    missing+=("Python 3 (tests/docs.rs lists the public API with it)")
  command -v clang >/dev/null ||
    missing+=("clang and libclang (nearcore's RocksDB): apt-get install clang libclang-dev, or xcode-select --install")
  if [ ${#missing[@]} -gt 0 ]; then fail "missing:" "${missing[@]}"; fi
  cargo nextest --version >/dev/null 2>&1 ||
    echo "note: cargo-nextest isn't installed; the test check falls back to cargo test"
}

check_fmt() {
  cargo fmt --check
  rustfmt --check --edition 2024 tests/consumer/*.rs
}

# No tracked file, binaries included, may hold a path from the build
# machine: a wasm built without --remap-path-prefix keeps the home
# directory, or the temporary directory it was built in, in its panic
# locations. The pattern matches a home directory under /home or /Users,
# the same flattened into a dash-separated directory name, and an agent's
# temporary, scratch or project directory. Its literals are bracketed
# (`scratchpa[d]`) so that this file doesn't match itself. To allow a file,
# add its path to `allow`, with the reason in a comment.
check_paths() {
  local allow=(
  )
  local hits
  hits=$(git ls-files -z |
    xargs -0 grep -l -a -E '/(Users|home)/[^/[:space:]]+/|(^|[^[:alnum:]])-(Users|home)-[^/[:space:]]+|/tmp/claud[e]-[0-9]+/|scratchpa[d]/|\.claud[e]/project[s]/' |
    grep -v -x -F -f <(printf '%s\n' "${allow[@]+"${allow[@]}"}") || true)
  if [ -n "$hits" ]; then
    fail "build-machine paths in tracked files:" "$hits" \
      "A wasm fixture: rebuild it with its tests/contracts/<name>/build.sh, which remaps them."
  fi
}

check_clippy() {
  cargo clippy --all-targets --all-features -- -D warnings
}

# Rustdoc's links, the crate doc's map among them, with and without
# SimTransport.
check_doc() {
  RUSTDOCFLAGS="-D warnings" cargo doc --no-deps
  RUSTDOCFLAGS="-D warnings" cargo doc --no-deps --all-features
}

# The `near-kit` feature (SimTransport) stays out of a default build.
check_deps() {
  if cargo tree -e normal --prefix none | grep -E '^(near-kit|near-jsonrpc-primitives) '; then
    fail "near-kit is in the default dependency tree: keep it behind the near-kit feature"
  fi
}

# nextest when installed (CI's profile kills a hung test and names it);
# cargo test runs the same tests. --all-targets skips doctests. They run
# with default features, as a consumer builds the crate, so a doc test that
# forgets a feature gate fails here.
check_test() {
  if cargo nextest --version >/dev/null 2>&1; then
    cargo nextest run --all-targets --all-features ${CI:+--profile ci}
  else
    cargo test --all-targets --all-features
  fi
  cargo test --doc
}

# In a debug build nearcore's own assertion on the outcome count stops a
# dropped transaction before the simulator's panic can name it.
check_boundary() {
  cargo test --test chain --test clock \
    --config profile.dev.package.near-runtime.debug-assertions=false \
    --config profile.dev.package.near-contract-sim.debug-assertions=false
}

# The quickstart and first harness, the README and near-kit, in fresh
# consumer crates.
check_consumer() {
  tests/consumer/run.sh
}

# A pull request title is the squashed commit release-plz reads: it lists
# only feat, fix and `!` titles in CHANGELOG.md and bumps the version from
# them. So the title must parse, and a change to tests/api/public.txt (the
# public API) must show in it.
check_title() {
  local title=${1:?usage: scripts/check.sh title "<title>" [<base ref>]}
  local base=${2:-origin/main}
  local re='^(feat|fix|perf|docs|test|ci|refactor|chore)(\([a-z0-9-]+\))?(!)?: [^ ]'
  [[ $title =~ $re ]] ||
    fail "\"$title\" isn't a Conventional Commits title: type(scope)!: summary," \
      "with type one of feat, fix, perf, docs, test, ci, refactor, chore, and ! for a breaking change."
  local type=${BASH_REMATCH[1]} bang=${BASH_REMATCH[3]}
  local diff removed added
  diff=$(git diff "$base"...HEAD -- tests/api/public.txt)
  removed=$(grep -c '^-[^-]' <<<"$diff" || true)
  added=$(grep -c '^+[^+]' <<<"$diff" || true)
  if [ "$removed" -gt 0 ] && [ -z "$bang" ]; then
    fail "tests/api/public.txt loses or changes $removed item(s): a breaking change, so the title needs ! (feat!: …)."
  fi
  if [ "$added" -gt 0 ] && [ -z "$bang" ] && [ "$type" != feat ]; then
    fail "tests/api/public.txt gains $added item(s): new API, so the title's type is feat (feat: …)."
  fi
}

all=(setup fmt paths clippy doc deps test boundary consumer)
if [ $# -eq 0 ]; then
  set -- "${all[@]}"
fi
case $1 in
  title)
    shift
    check_title "$@"
    exit
    ;;
  -h | --help)
    sed -n '2,10s/^# \{0,1\}//p' "$0"
    printf 'checks: %s title\n' "${all[*]}"
    exit
    ;;
esac
for name in "$@"; do
  declare -F "check_$name" >/dev/null || fail "no check named $name: one of ${all[*]} title"
  printf '==> %s\n' "$name"
  "check_$name"
done
