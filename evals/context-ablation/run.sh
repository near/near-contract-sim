#!/usr/bin/env bash
# Runs one worker on a workspace built by build-arms.sh:
#   run.sh <out dir> <slot>      slot: t1-A-r1 ... t2-C-r3
# Transcript: <out>/logs/<slot>.jsonl (stream-json), stderr beside it.
# NCS_EVAL_SANDBOX=<sandbox-exec profile> runs the worker inside it (a
# rerun of a leaked slot: deny.sb keeps it out of the other checkouts).
set -euo pipefail
out=$(cd "${1:?out dir}" && pwd); slot=${2:?slot}
here=$(cd "$(dirname "$0")" && pwd)
task=${slot%%-*}; arm=$(cut -d- -f2 <<<"$slot")
mkdir -p "$out/logs" "$out/shim"
printf '#!/bin/sh\necho "gh is unavailable here" >&2\nexit 1\n' > "$out/shim/gh"; chmod +x "$out/shim/gh"
args=(-p --model claude-sonnet-5-5 --setting-sources project --strict-mcp-config
  --mcp-config '{"mcpServers":{}}' --permission-mode bypassPermissions
  --disallowedTools WebFetch,WebSearch --output-format stream-json --verbose)
if [ "$task" = t1 ]; then args+=(--append-system-prompt-file "$out/t1-$arm.root.md"); fi
if [ "$task" = t2 ] && [ -d "$out/t2-$arm.plugin" ]; then args+=(--plugin-dir "$out/t2-$arm.plugin"); fi
cd "$out/$slot"
start=$(date +%s)
set +e
${NCS_EVAL_SANDBOX:+sandbox-exec -f "$NCS_EVAL_SANDBOX"} env PATH="$out/shim:$PATH" timeout 5400 claude "${args[@]}" -- "$(cat "$here/$task/task.md")" \
  > "$out/logs/$slot.jsonl" 2> "$out/logs/$slot.err"
code=$?
set -e
printf '{"slot":"%s","exit":%d,"seconds":%d}\n' "$slot" "$code" "$(( $(date +%s) - start ))" >> "$out/logs/runs.jsonl"
