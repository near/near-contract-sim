"""Totals each run's score (PREREGISTRATION.md), takes each arm's median,
and applies the prune rule to each unit.

    python3 -I score.py <out dir>   -> <out>/scores.json, and a table
"""
import json
import pathlib
import statistics
import sys

out = pathlib.Path(sys.argv[1]).resolve()
grade = out / "grade"
judge = json.loads((out / "judge.json").read_text())
oracle = json.loads((grade / "oracle.json").read_text())
# A planted bug the oracle suite can't kill is equivalent: dropped.
kept = [m for m, r in oracle.items() if m not in ("slot", "original") and r == "fail"]
dropped = [m for m, r in oracle.items() if m not in ("slot", "original") and r != "fail"]
assert oracle["original"] == "pass", "the oracle fails on the original"

runs = {}
for f in sorted(grade.glob("t[12]-[ABC]-r[0-9].json")):
    g = json.loads(f.read_text())
    slot = g["slot"]
    j = judge.get(slot, {}).get("score") or 0
    if slot.startswith("t1"):
        points = g["probe_points"] + j
        detail = {k: g[k] for k in ("unit", "integration", "regression", "lint", "suite", "title")}
    else:
        gate = g["original"] == "pass"
        killed = [m for m in kept if g.get(m) == "fail"]
        points = (2 if gate else 0) + (7 * len(killed) / len(kept) if gate else 0) + j
        detail = {"gate": gate, "killed": len(killed), "of": len(kept),
                  "survived": [m for m in kept if m not in killed]}
    runs[slot] = {"points": round(points, 2), "judge": j, **detail}

median = {}
for task in ("t1", "t2"):
    for arm in "ABC":
        pts = [r["points"] for s, r in runs.items() if s.startswith(f"{task}-{arm}-")]
        median[f"{task}-{arm}"] = statistics.median(pts) if pts else None

UNITS = [
    ("t1", "P", "A", "B", "Test-first and Titles bullets; CONTRIBUTING Setup, Checks, Releases"),
    ("t1", "D", "B", "C", "Ownership bullet; CONTRIBUTING How it works"),
    ("t2", "R", "A", "B", "the seven everyday skill pages"),
    ("t2", "S", "B", "C", "SKILL.md"),
]
decisions = []
for task, unit, with_, without, what in UNITS:
    w, wo = median[f"{task}-{with_}"], median[f"{task}-{without}"]
    gap = None if w is None or wo is None else round(w - wo, 2)
    keep = gap is not None and gap >= 2.0
    note = "hurt" if gap is not None and gap <= -2.0 else ("ceiling" if w and wo and min(w, wo) >= 9.5 else "")
    decisions.append({"task": task, "unit": unit, "what": what, "with": w, "without": wo,
                      "gap": gap, "decision": "keep" if keep else "delete", "note": note})
r_kept = any(d["unit"] == "R" and d["decision"] == "keep" for d in decisions)
for d in decisions:
    if d["unit"] == "S" and r_kept and d["decision"] == "delete":
        d["decision"], d["note"] = "keep", "carrier of R"

(out / "scores.json").write_text(json.dumps(
    {"runs": runs, "median": median, "decisions": decisions,
     "mutants_kept": kept, "mutants_dropped": dropped}, indent=1))
for s, r in sorted(runs.items()):
    print(s, r)
print(json.dumps(median))
for d in decisions:
    print(d)
