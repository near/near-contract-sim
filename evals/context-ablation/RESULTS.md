# Context ablation: results

The design is in PREREGISTRATION.md, committed before the first
replicate. The raw files are in `results/`:

- `scores.json`: per-run points, medians and decisions;
- `grade/`: each run's probe results;
- `judge.json` and `judge-key.json`: the blinded verdicts and the label
  key;
- `audit.json`: what each run opened.

The worker was Sonnet 5.5 and the judge Opus 5.5. That's 18 runs, 3 per
arm per task.

## Inventory (step 1)

Agent-facing text before this work, with each claim classed as restating
code (R), mechanically enforceable (E) or judgment (J):

| file | bytes | R | E | J | outcome |
|---|---|---|---|---|---|
| AGENTS.md (by claim) | 4518 | 7 | 4 | 3 | R deleted (four restated existing tests or CI); E converted (below); J went to the ablation, failed, deleted |
| CONTRIBUTING.md (by section) | 10365 | 5 | 4 | 5 | R deleted; E converted (setup, the CI list, titles, fixture provenance); J (How it works ×4, Releases) went to the ablation, failed, deleted; the license stays |
| skills/…/SKILL.md | 5061 | 6 | 3 | 14 | ablation: failed (S), body deleted (PR 2) |
| 7 everyday reference pages | 53,561 | 149 | 21 | 67 | ablation: failed (R), deleted (PR 2) |
| 7 other reference pages | 66,590 | 85 | 20 | 143 | not exercised by either task, so kept, untested |
| README.md, tests/res/*.md, CHANGELOG, SECURITY | — | — | — | — | human-facing or provenance records; out of scope |

The skill counts come from a claim-level audit of each page; they're
±15%. Already enforced before this work, so their prose was deleted:

- the public API list (`tests/docs.rs`, whose failure message names the
  command);
- compiled docs (`tests/docs.rs`);
- one nearcore release (`tests/manifest.rs`);
- `TxOutcome`'s `#[must_use]`.

Converted in step 2:

| rule | now |
|---|---|
| the command list and "CI runs cargo doc too" | `scripts/check.sh` (CI calls it, so the two can't drift) |
| no build-machine paths | `scripts/check.sh paths`, runnable locally; it caught two stray files during this work |
| Conventional Commits titles; `!` or `feat` when the public API changes | the `Title` workflow: `scripts/check.sh title` against the diff to `tests/api/public.txt` |
| no compatibility shims before 1.0 | `tests/manifest.rs` `no_item_is_deprecated` |
| record where a fixture comes from | `tests/docs.rs` `every_fixture_has_a_provenance`; it found `ecc_probe.wat` undocumented |
| setup: toolchain, cargo-near, Python, libclang | `scripts/check.sh setup`, which names what's missing and how to install it |

## Scorecard

| task | arm | runs (points) | median |
|---|---|---|---|
| T1 contributor fix (#39 replanted) | A: full AGENTS + CONTRIBUTING | 9.5, 9.5, 10 | 9.5 |
| | B: domain only | 9, 4, 10 | 9 |
| | C: minimal root | 9, 8.5, 9 | 9 |
| T2 consumer test suite (14 planted bugs) | A: whole skill | 9.5, 9, 9.5 | 9.5 |
| | B: SKILL.md only | 9.5, 10, 9.5 | 9.5 |
| | C: no skill | 9.5, 9.5, 9.5 | 9.5 |

| unit | with − without | decision |
|---|---|---|
| T1 P: the Test-first and Titles bullets; CONTRIBUTING's Setup, Checks and Releases | 9.5 − 9 = 0.5 | delete |
| T1 D: the Ownership bullet; CONTRIBUTING's How it works | 9 − 9 = 0 | delete |
| T2 R: the seven everyday pages | 9.5 − 9.5 = 0, at the ceiling | delete |
| T2 S: SKILL.md | 9.5 − 9.5 = 0, at the ceiling | delete |

The decisions are the same on probe points alone, without the judge:

- **T1:** A has median 9, B and C 8.
- **T2:** A has median 8.5, B 8.5, C 8.5.

The oracle suite (`t2/oracle`) kills all 14 planted bugs, so none was
dropped as equivalent.

## What was opened

- **T1:** no run opened AGENTS.md, CONTRIBUTING.md, the README or a skill
  page. Claude Code doesn't load a repo's AGENTS.md (or, headless in an
  untrusted directory, its CLAUDE.md), so the root text reached the
  workers only through the appended system prompt. CONTRIBUTING.md was
  never read by anyone. That's why a one-line `CLAUDE.md` (`@AGENTS.md`)
  now delivers the minimal root.
- **T2 A:** every run invoked the skill and opened the same four pages:
  quickstart, sim, stubs and faults. Ten of the fourteen pages were never
  opened in any run: transactions, outcomes-and-effects, blocks-and-clock,
  fidelity, migrating, mpc, near-kit, audit, harness and explore.
- **T2 B and C:** the runs looked for quickstart.md, which SKILL.md or the
  README links. Three of them searched the whole disk for it (see
  Deviations).

## Where text helped or hurt

- **Titles (helped, now enforced):**
  - A wrote a conventional `fix:` title in 3 of 3 runs, B and C in 3 of 6.
  - It's the only behavior that followed a bullet, and it's worth 1 point,
    below the threshold. The `Title` check now catches it on every pull
    request.
- **Efficiency (helped, not scored):**
  - With the skill, T2 runs took 12, 12 and 16 turns; without it, 16 to
    28.
  - The same suites came out a little cheaper.
- **No harm measured.** The one low score (B-r2, 4 points) is a design
  choice the task left open. Its fix also matches a method without its
  receiver (`on_keep`), which PR #39 rejects. No arm's text speaks to
  that.

## Recurring failures

- **Callback access control (8 of 9 T2 runs):** no test that the
  `#[private]` callback refuses an outside caller (planted bug m06).
  - Explore's outsider sweep (`SELF_ONLY`) already catches this in an
    audit.
  - The everyday API has no natural hook. A candidate is an opt-in check
    that calls each callback the run saw from an outsider. It's left as a
    follow-up, not prose.
- **Non-conventional titles (4 of 9 T1 runs):** covered by the `Title`
  check.
- **A real contract bug the workers found:**
  - Most suites hit a real bug in the desk contract.
  - A full batch of control-character tickets makes `on_issued` run out
    of gas, because the event escapes each byte into six.
  - They `#[ignore]`d the test with a note. That's a finding about the
    fixture, not about the docs.

## Deviations

- **t2-B-r3 leak and rerun.**
  - Its `find /` for the missing quickstart.md found another checkout of
    this repo, and it read the reference pages there.
  - As registered, the slot was rerun with that directory blocked: under
    `sandbox-exec` with `deny.sb`, on a fresh workspace and alone, after
    wave 3's T2 runs.
  - The leaked run is not scored.
- **Paths seen but not read.**
  - t2-B-r1, t2-B-r2 and t2-A-r3 also ran `find /` and saw other paths.
    t2-B-r1 also listed the eval's out dir.
  - A scan of every T2 transcript (tool results included) for text that
    only the reference pages or the oracle suite hold found none in any
    B or C run.
  - The leaked original lights up on the same scan, so it works.
- **Wave 3's run-time bookkeeping was lost.**
  - `run.sh` was edited (to add the sandbox) while wave 3's copies were
    still running it, so their post-run logging failed.
  - The workers themselves ended normally. Their times come from the
    transcripts.
- **Grading crashed and restarted.**
  - A grading chain was killed and restarted, and two graders collided on
    t1-C-r2.
  - Both were stopped, and t1-C-r2 was graded again from a clean copy.
- **SKILL.md becomes a stub, not nothing.**
  - The rule deletes its body (S). The seven untested pages need an
    index for the plugin.
  - So PR 2 keeps a stub: frontmatter, plus links to those pages.

## Limits

- **Small sample.** Three runs per arm. A 2-point median rule can't see
  effects smaller than that, and both tasks sit near the ceiling.
- **T2 pre-supplied the setup.** The scaffold (the manifest, test
  threads, opt-levels and a prebuilt wasm) gave every arm the setup the
  quickstart teaches. The eval measured whether the skill improves a
  suite's design once set up, not whether it gets an agent set up.
- **T1 is one small fix.** It touches no public API, so the
  public-API-list and `!` rules weren't exercised. Those are enforced
  now anyway.
- **One worker model.** Sonnet 5.5 only. A weaker model might use the
  text more.
- **Pages left untested.** Neither task exercised the audit-layer pages
  or migrating, mpc, near-kit and fidelity. They stay until a task that
  needs them (an audit, a port) is run the same way.
