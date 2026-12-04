# Working on near-contract-sim

An in-process, single-shard NEAR chain for contract tests: nearcore's own
`Runtime::apply` over an in-memory trie.

`scripts/check.sh` runs what CI runs (`--help` lists the parts), and must
pass before a change is done. While iterating, run one file of `tests/`
with `cargo test --test <name>`. The first build compiles nearcore and is
slow.
