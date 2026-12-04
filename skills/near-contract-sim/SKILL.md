---
name: near-contract-sim
description: "Audits NEAR smart contracts with near-contract-sim's explore layer (invariant campaigns: harnesses, scans, curves and searches with shrunk, replayable findings), ports near-sdk testing_env! and near-workspaces tests to the simulator, tests yield-based (MPC-style) contracts, runs near-kit client code on the simulator, and says how far a simulated result carries to a real node. Use when the user asks to audit or hunt for bugs in a NEAR contract or deployed wasm, to check token or accounting invariants, to port testing_env! or near-workspaces tests, to test yields or an MPC-style contract, to run near-kit code against the simulator, or how closely the simulator matches a node."
---

- [references/audit.md](references/audit.md): the audit checklist, with a first harness in one file.
- [references/harness.md](references/harness.md): ops, checks, `Books`, plans and excuses.
- [references/explore.md](references/explore.md): `scan`, `curves`, `search`, replays and `diff`.
- [references/migrating.md](references/migrating.md): `testing_env!` and near-workspaces idioms, one per row.
- [references/mpc.md](references/mpc.md): yield-based contracts, with near/mpc as the example.
- [references/near-kit.md](references/near-kit.md): near-kit client code on the simulator.
- [references/fidelity.md](references/fidelity.md): what matches a node, what differs, and what isn't modeled.
