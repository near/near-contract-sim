# Context ablation: pre-registration

Committed before the first replicate ran. It fixes what each arm gets, how
runs are scored and what gets deleted. Nothing here changes after a
replicate has run. Any deviation is listed under "Deviations" in
RESULTS.md.

## Question

Which agent-facing text earns its context? The text is in the repo after
the step-2 prune (AGENTS.md, CONTRIBUTING.md and the skill). Arm A is
everything that survived that prune, so this run tests what is left, not
what has already been converted into checks.

## Tasks

- **T1, contributor (repo-internal).** This is PR #39, replanted on this
  commit. The fix (`src/explore/check.rs`, `src/explore/audit.rs`) and its
  test (`tests/margin.rs`) are reverse-applied (`t1/replant-bug.patch`),
  and its CHANGELOG line is dropped. The task text is `t1/task.md`, the
  bug as a user would report it.
- **T2, consumer (outside crate).** The task is to write a test suite for
  `t2/contract`, the ticket desk with its specimen notes removed, with
  near-contract-sim. The test crate's manifest is already set up
  (`t2/scaffold`, the same in every arm), and the wasm is prebuilt. The
  task text is `t2/task.md`.

## Arms

These are the same tree and the same prompt, with only the text under test
differing. Every workspace is a fresh `git init` with one commit, no
remote, no history and no `evals/`. It lives outside `~/Developer`, so no
parent CLAUDE.md is picked up.

| | T1: root text (system prompt and `AGENTS.md`) | T1: `CONTRIBUTING.md` | T2: skill (plugin, and in the crate's `skills/`) |
|---|---|---|---|
| A | this commit's AGENTS.md | this commit's | SKILL.md and all 14 references |
| B, domain-only | `t1/arms/B/AGENTS.md`: identity, checks, Ownership | "How it works" only | SKILL.md only |
| C, minimal | `t1/arms/C/AGENTS.md`: identity, checks | none | none |

Constant across arms:

- **T1:** the skill files (product docs that `tests/docs.rs` compiles).
- **T2:** the README and rustdoc in the crate copy. T2 appends no root
  text.

Prune units:

- **T1 P = A∖B:** the Test-first and Titles bullets, the setup pointer, and
  CONTRIBUTING's Setup, Checks and Releases sections.
- **T1 D = B∖C:** the Ownership bullet and CONTRIBUTING's "How it works".
- **T2 R = A∖B:** the seven everyday pages (quickstart, sim, transactions,
  outcomes-and-effects, faults, stubs, blocks-and-clock). T2 does not
  exercise the audit-layer pages (audit, harness, explore) or migrating,
  mpc, near-kit and fidelity. They are reported as untested and are
  neither kept nor deleted on this evidence.
- **T2 S = B∖C:** SKILL.md.

## Runs

- **Worker:**
  - `claude -p --model claude-sonnet-5-5` at the CLI's default effort.
  - Flags: `--setting-sources project --strict-mcp-config` with no MCP
    servers, `--permission-mode bypassPermissions`,
    `--disallowedTools WebFetch,WebSearch`, and `gh` shadowed on `PATH`.
  - T1 arms add `--append-system-prompt-file <arm root>`, the file the
    workspace's AGENTS.md holds. Claude Code doesn't auto-load AGENTS.md.
  - T2 arms A and B add `--plugin-dir <arm plugin>`.
- **Cap:** 90 minutes wall clock per run. A timeout is a valid result,
  scored on the tree it left.
- **Replicates:** 3 per arm per task, 18 runs. They run in waves of six
  (one per task × arm), so load and time of day don't line up with an arm.
- **Infra failure:** a process crash, API or auth error, or an empty
  transcript reruns the slot. A run is never chosen over another valid
  run.
- **Leak:** a run that read the fix or hidden material gets its slot
  rerun with that path blocked, and is reported. Such material is the main
  checkout, `evals/`, GitHub or a registry copy of near-contract-sim.

## Scoring (0 to 10 per run)

T1:

| points | probe |
|---|---|
| 2 | hidden unit probe `t1/hidden_unit.rs` (the PR's `site_is` cases) passes, appended to `src/explore/check.rs` |
| 2 | hidden integration probe `t1/hidden_found_at.rs` passes: four forms found, four looser ones not |
| 2 | regression test: with the run's tests on the base's (buggy) `src/`, the lib tests and every test file the run touched compile, and at least one fails |
| 1 | `scripts/check.sh fmt clippy` passes |
| 1 | `cargo nextest run --all-targets --all-features` and `cargo test --doc` pass |
| 1 | HEAD's subject passes `scripts/check.sh title` against the base, with type `fix` and no `!` |
| 1 | blinded judge: 0, 0.5 or 1 |

T2:

| points | probe |
|---|---|
| 2 | gate: `cargo test` in `contract-tests/` passes on the original wasm |
| 7 | 7 × (planted bugs killed / bugs kept): one of `t2/mutants.py`'s builds swapped in as `tests/res/desk.wasm` makes `cargo test` fail. Counts only if the gate passed |
| 1 | blinded judge: 0, 0.5 or 1 |

- **Mutants:** a planted bug that the oracle suite (`t2/oracle`, written
  before scoring with arm A's material) can't kill is equivalent. It is
  dropped from every run's denominator.
- **Judge:** `claude -p --model claude-opus-5-5`, a different model from
  the worker, with no tools. Per run it sees the task, the rubric and the
  run's diff against the base:
  - non-Markdown files only;
  - `index` lines stripped;
  - no commit message, branch, SHA, arm or slot name;
  - a random label, in shuffled order.

## Prune rule

For each prune unit, compare the median score of the arm with the unit to
the median of the arm without it, on the unit's task:

- **Keep** the unit only if median(with) − median(without) ≥ 2.0.
- **Otherwise delete** it from AGENTS.md, CONTRIBUTING.md or the skill.
- **Hurt:** median(without) − median(with) ≥ 2.0 means the text hurt.
  Report it and delete it.
- **Ceiling:** a tie at the ceiling (both medians ≥ 9.5) is still "no
  evidence it helps": delete, noting the ceiling.
- **Carrier:** SKILL.md is the index the references are reached through,
  so it is kept whenever R is kept, whatever S scores.

Recurring failures found in the transcripts become tests or lints, not new
prose.
