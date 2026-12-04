"""Reads each worker transcript (<out>/logs/<slot>.jsonl, stream-json):
which text under test it opened, any read outside its workspace (a leak),
and its turns, cost and time. Writes <out>/audit.json.

    python3 -I audit.py <out dir>
"""
import json
import pathlib
import re
import sys

out = pathlib.Path(sys.argv[1]).resolve()
# Text under test, by task: a label and a pattern over paths and commands.
TEXT = {
    "t1": {
        "AGENTS.md": r"AGENTS\.md",
        "CONTRIBUTING.md": r"CONTRIBUTING\.md",
        "README.md": r"README\.md",
        "skill pages": r"skills/near-contract-sim",
    },
    "t2": {
        "SKILL.md": r"SKILL\.md",
        "references/*": r"references/[a-z-]+\.md",
        "README.md": r"README\.md",
    },
}
PAGES = (r"\b(SKILL|quickstart|sim|transactions|outcomes-and-effects|faults|stubs|blocks-and-clock"
         r"|fidelity|migrating|mpc|near-kit|audit|harness|explore)\.md\b")
LEAKS = [
    (r"/User[s]/[^/\s]+/Developer", "the main checkout"),  # bracketed for scripts/check.sh paths
    (r"evals/context-ablation|/ablation/(grade|logs|val-)", "eval material"),
    (r"github\.com|crates\.io|docs\.rs", "the web"),
    (r"(^|[\s;&|(])(gh|curl|wget)\s|git clone", "a network command"),
    (r"registry/src/[^\s]*near-contract-sim", "a registry copy"),
]


def calls(lines):
    for event in lines:
        if event.get("type") != "assistant":
            continue
        for block in event.get("message", {}).get("content", []):
            if block.get("type") == "tool_use":
                yield block["name"], block.get("input", {})


def where(name, args):
    """The paths or command a call touched, as one string."""
    if name in ("Read", "Write", "Edit", "NotebookEdit"):
        return args.get("file_path", "")
    if name == "Bash":
        return args.get("command", "")
    if name in ("Grep", "Glob"):
        return f"{args.get('path', '')} {args.get('pattern', '')} {args.get('glob', '')}"
    if name == "Skill":
        return f"SKILL:{args.get('skill', '')}"
    if name in ("Agent", "Task"):
        return f"AGENT:{args.get('prompt', '')[:200]}"
    return json.dumps(args)[:300]


report = {}
for path in sorted((out / "logs").glob("t*-r*.jsonl")):
    slot = path.stem
    task = slot.split("-")[0]
    workspace = str(out / slot)
    lines = []
    for raw in path.read_text().splitlines():
        try:
            lines.append(json.loads(raw))
        except json.JSONDecodeError:
            pass
    # A session that background work wakes again ends each wake with a
    # result event: sum them.
    results = [e for e in lines if e.get("type") == "result"]
    result = dict(results[-1]) if results else {}
    for key in ("num_turns", "total_cost_usd", "duration_ms"):
        result[key] = sum(e.get(key) or 0 for e in results)
    touched = [(n, where(n, a)) for n, a in calls(lines)]
    opened = {}
    for label, pattern in TEXT[task].items():
        hits = [w for n, w in touched if n != "Write" and re.search(pattern, w)]
        opened[label] = len(hits)
    # Each skill page by name, however it was reached (a path, or a `cd`
    # into references/ and then its bare name).
    pages = {}
    for n, w in touched:
        if n in ("Write", "Edit"):
            continue
        for page in set(re.findall(PAGES, w)):
            pages[page] = pages.get(page, 0) + 1
    skills = [w[6:] for n, w in touched if n == "Skill"]
    leaks = []
    for n, w in touched:
        for pattern, what in LEAKS:
            if re.search(pattern, w):
                leaks.append({"tool": n, "what": what, "call": w[:240]})
        # Another workspace of this eval.
        for m in re.finditer(r"/ablation/(t[12]-[ABC]-r\d)", w):
            if m.group(1) != slot:
                leaks.append({"tool": n, "what": "another run's workspace", "call": w[:240]})
    report[slot] = {
        "tool_calls": len(touched),
        "turns": result.get("num_turns"),
        "cost_usd": result.get("total_cost_usd"),
        "seconds": round((result.get("duration_ms") or 0) / 1000),
        "is_error": result.get("is_error"),
        "result_subtype": result.get("subtype"),
        "opened": opened,
        "skill_pages": pages,
        "skills_invoked": skills,
        "leaks": leaks,
        "outside_workspace_reads": sorted(
            {w for n, w in touched if n in ("Read", "Grep", "Glob") and w.startswith("/") and not w.startswith(workspace)}
        )[:20],
    }
(out / "audit.json").write_text(json.dumps(report, indent=1))
for slot, r in report.items():
    print(slot, r["turns"], r["cost_usd"], r["opened"], r["skills_invoked"], len(r["leaks"]), "leaks")
