"""The blinded judge (PREREGISTRATION.md): each run's diff against its base
(non-Markdown files, no Cargo.lock, no `index` lines, no commit message,
branch, SHA, arm or slot) under a random label, in shuffled order, scored
0, 0.5 or 1 by a model other than the worker's, with no tools.

    python3 -I judge.py <out dir>   -> <out>/judge.json (and judge-key.json)
"""
import json
import os
import pathlib
import random
import re
import subprocess
import sys
import tempfile

out = pathlib.Path(sys.argv[1]).resolve()
here = pathlib.Path(__file__).resolve().parent
MODEL = "claude-opus-5-5"
RUBRIC = {
    "t1": """1: the fix finds the batch receipt by each one of its calls, still by the whole
list and the op's name, and by nothing looser (no prefix of a method, no
trailing comma, no bare method without its receiver, no other receiver); the
docs of the changed function say so; a test pins the new behavior; the diff
is focused. 0.5: correct, but the docs or the test are missing, or the diff
carries unrelated changes. 0: wrong, over-matching, or no fix.""",
    "t2": """1: the tests assert state and effects (balances, pending, total, what the
issuer was paid, the event) after each flow, cover both the issuer's success
and its failure, the callback's access control and the documented limits, and
are readable and deterministic. 0.5: the main flows are covered, but the tests
assert mostly statuses, or miss the failure path. 0: shallow or broken.""",
}


def diff(slot):
    ws = out / slot
    base = subprocess.check_output(["git", "rev-list", "--max-parents=0", "HEAD"], cwd=ws, text=True).strip()
    with tempfile.TemporaryDirectory() as tmp:
        env = dict(os.environ, GIT_INDEX_FILE=f"{tmp}/index")
        subprocess.run(["git", "read-tree", "HEAD"], cwd=ws, env=env, check=True)
        subprocess.run(["git", "add", "-A"], cwd=ws, env=env, check=True)
        text = subprocess.check_output(
            ["git", "diff", "--cached", base, "--", ".", ":!*.md", ":!**/Cargo.lock", ":!**/target/**"],
            cwd=ws, env=env, text=True)
    text = "\n".join(l for l in text.splitlines() if not l.startswith("index "))
    return text[:60000] + ("\n[diff cut at 60000 chars]" if len(text) > 60000 else "")


slots = sorted(p.name for p in out.iterdir() if re.fullmatch(r"t[12]-[ABC]-r\d", p.name))
rng = random.Random(int.from_bytes(os.urandom(8), "big"))
labels = {s: "".join(rng.choice("ABCDEFGHJKLMNPQRSTUVWXYZ") for _ in range(5)) for s in slots}
rng.shuffle(slots)
(out / "judge-key.json").write_text(json.dumps(labels, indent=1))
scores = {}
for slot in slots:
    task = slot.split("-")[0]
    prompt = f"""You grade one anonymous submission for a coding task. You see only its
diff. Judge the code, not its style of commit or prose.

## The task
{(here / task / 'task.md').read_text()}
## Rubric
{RUBRIC[task]}

## Submission {labels[slot]}: diff against the starting tree
```diff
{diff(slot)}
```

Answer with one line of JSON and nothing else:
{{"score": 0 | 0.5 | 1, "reason": "<one sentence>"}}"""
    with tempfile.TemporaryDirectory() as cwd:
        r = subprocess.run(
            ["claude", "-p", "--model", MODEL, "--tools", "", "--setting-sources", "project",
             "--strict-mcp-config", "--mcp-config", '{"mcpServers":{}}', "--output-format", "json", "--", prompt],
            cwd=cwd, capture_output=True, text=True, timeout=900)
    try:
        text = json.loads(r.stdout)["result"]
        verdict = json.loads(re.search(r"\{.*\}", text, re.S).group(0))
    except Exception as e:  # noqa: BLE001
        verdict = {"score": None, "reason": f"unparsed: {e}: {r.stdout[-300:]} {r.stderr[-300:]}"}
    scores[slot] = {"label": labels[slot], **verdict}
    print(labels[slot], verdict)
(out / "judge.json").write_text(json.dumps(scores, indent=1))
