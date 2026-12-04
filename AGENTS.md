# Working on near-contract-sim

An in-process, single-shard NEAR chain for contract tests: nearcore's own
`Runtime::apply` over an in-memory trie. Setup is in CONTRIBUTING.md.

`scripts/check.sh` runs what CI runs (`--help` lists the parts), and must
pass before a change is done. While iterating, run one file of `tests/`
with `cargo test --test <name>`. The first build compiles nearcore and is
slow.

What the checks can't judge:

- **Test first.** Reproduce a bug, or pin down new behavior, with a
  failing test against the simulator, then make it pass. A change to
  scheduling, holds, faults or replay needs a regression test of that
  behavior.
- **Ownership.** nearcore's runtime owns execution; the simulator owns
  the schedule, the clock and receipt rewrites; a contract's tests own its
  properties. Say which one a semantic change affects. A search or scan
  checks the executions it ran: never claim a bounded campaign proves a
  contract correct, or that a forced fault or hold can happen on the real
  network.
- **Titles.** A pull request's title is its squashed commit, and
  release-plz lists only `feat`, `fix` and `!` titles in the CHANGELOG: a
  change a user can see takes one of those. Before 1.0 a breaking change
  replaces the old API outright and takes `!`.
