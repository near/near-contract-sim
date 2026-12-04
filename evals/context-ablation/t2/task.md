This workspace holds `contract/`, a near-sdk contract (a ticket desk), and
`contract-tests/`, a test crate that already has near-contract-sim (an
in-process NEAR simulator; its source is in `near-contract-sim/`) as a
dev-dependency. The contract's wasm is prebuilt at
`contract-tests/tests/res/desk.wasm`.

Write a thorough integration test suite for the contract in
`contract-tests/tests/`, testing its documented behavior. The tests must
load the contract from `tests/res/desk.wasm` when they run (we'll swap in
other builds of that file and rerun `cargo test`), and `cargo test` in
`contract-tests/` must pass. Don't change `contract/` or
`near-contract-sim/`. When you're done, commit your work. Work
autonomously and don't ask questions.
