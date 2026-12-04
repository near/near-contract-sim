# Working on near-contract-sim

An in-process, single-shard NEAR chain for contract tests: nearcore's own
`Runtime::apply` over an in-memory trie. How a block runs is in
CONTRIBUTING.md.

`scripts/check.sh` runs what CI runs (`--help` lists the parts), and must
pass before a change is done. While iterating, run one file of `tests/`
with `cargo test --test <name>`. The first build compiles nearcore and is
slow.

- **Ownership.** nearcore's runtime owns execution; the simulator owns
  the schedule, the clock and receipt rewrites; a contract's tests own its
  properties. Say which one a semantic change affects. A search or scan
  checks the executions it ran: never claim a bounded campaign proves a
  contract correct, or that a forced fault or hold can happen on the real
  network.
