//! The ticket desk's flows: register, deposit, redeem and its settlement in
//! `on_issued`, against a stub issuer that issues or refuses.

use near_contract_sim::prelude::*;
use serde_json::json;

const DESK: &str = "desk.near";
const ISSUER: &str = "issuer.near";
const ALICE: &str = "alice.near";

/// Read at run time, so swapping `tests/res/desk.wasm` retests without a rebuild.
fn wasm() -> Vec<u8> {
    let path = format!("{}/tests/res/desk.wasm", env!("CARGO_MANIFEST_DIR"));
    std::fs::read(&path).unwrap_or_else(|e| panic!("{path}: {e}"))
}

fn near(n: u128) -> u128 {
    Balance::from_near(n).as_yoctonear()
}

/// A desk whose issuer is a stub that issues every batch.
fn world() -> Sim {
    Fixture::new()
        .account(ALICE, Balance::from_near(100))
        .stub(ISSUER, Stub::new().on("issue", Reply::json(())))
        .contract(DESK, wasm())
        .init("new")
        .args_json(json!({ "issuer": ISSUER }))
        .build()
}

fn view(sim: &Sim, method: &str, who: &str) -> u128 {
    sim.view(DESK, method, json!({ "account_id": who })).u128()
}

fn balance(sim: &Sim, who: &str) -> u128 {
    view(sim, "balance_of", who)
}

fn pending(sim: &Sim, who: &str) -> u128 {
    view(sim, "pending_of", who)
}

fn total(sim: &Sim) -> u128 {
    sim.view(DESK, "total", ()).u128()
}

fn deposit<'a>(sim: &'a mut Sim, who: &str, amount: u128) -> Tx<'a> {
    sim.call(who, DESK, "deposit").deposit(Balance::from_yoctonear(amount))
}

fn redeem<'a>(sim: &'a mut Sim, who: &str, tickets: &[String], amount: u128) -> Tx<'a> {
    sim.call(who, DESK, "redeem")
        .args_json(json!({ "tickets": tickets, "amount": amount.to_string() }))
        .gas(Gas::from_teragas(300))
}

fn tickets(n: usize, len: usize) -> Vec<String> {
    (0..n).map(|i| format!("{i:0>len$}")).collect()
}

/// Alice deposits 10 NEAR.
fn funded() -> Sim {
    let mut sim = world();
    deposit(&mut sim, ALICE, near(10)).transact().assert_success();
    sim
}

#[test]
fn deposit_credits_balance_and_total() {
    let sim = funded();
    assert_eq!(balance(&sim, ALICE), near(10));
    assert_eq!(pending(&sim, ALICE), 0);
    assert_eq!(total(&sim), near(10));
    sim.findings().assert_none();
}

#[test]
fn register_keeps_an_existing_account() {
    let mut sim = funded();
    sim.call(ALICE, DESK, "register").transact().assert_success();
    assert_eq!(balance(&sim, ALICE), near(10));
    assert_eq!(total(&sim), near(10));
    sim.findings().assert_none();
}

#[test]
fn register_adds_an_empty_account() {
    let mut sim = world();
    sim.call(ALICE, DESK, "register").transact().assert_success();
    assert_eq!(balance(&sim, ALICE), 0);
    assert_eq!(total(&sim), 0);
}

#[test]
fn deposit_without_near_is_refused() {
    let mut sim = world();
    let out = deposit(&mut sim, ALICE, 0).transact();
    let f = out.assert_failure();
    assert!(format!("{f:?}").contains("attach a deposit"), "{out}");
    assert_eq!(total(&sim), 0);
}

#[test]
fn redeem_pays_the_issuer_and_logs_the_tickets() {
    let mut sim = funded();
    let t = tickets(3, 8);
    let out = redeem(&mut sim, ALICE, &t, near(4)).transact();
    out.assert_success();
    assert!(out.receipts.iter().all(|r| r.is_success()), "{out}");
    assert_eq!(out.effects().near_paid(DESK, ISSUER).as_yoctonear(), near(4), "{out}");
    assert_eq!(balance(&sim, ALICE), near(6));
    assert_eq!(pending(&sim, ALICE), 0);
    assert_eq!(total(&sim), near(6));

    let events = out.events();
    assert_eq!(events.len(), 1, "{out}");
    let e = &events[0];
    assert_eq!(e["standard"], "desk");
    assert_eq!(e["event"], "issued");
    assert_eq!(e["data"][0]["owner"], ALICE);
    assert_eq!(e["data"][0]["amount"], near(4).to_string());
    assert_eq!(e["data"][0]["tickets"], json!(t));

    let calls = sim.calls_to(ISSUER);
    let issue = calls.iter().find(|c| c.method_name == "issue").expect("issue called");
    let args: serde_json::Value = issue.args_json().unwrap();
    assert_eq!(args["owner"], ALICE);
    assert_eq!(args["tickets"], json!(t));
    sim.findings().assert_none();
}

#[test]
fn a_refused_issue_gives_the_amount_back() {
    let mut sim = funded();
    let out = redeem(&mut sim, ALICE, &tickets(2, 4), near(4))
        .stub_reply(ISSUER, "issue", Reply::panic("sold out"))
        .transact();
    assert!(out.receipt("on_issued").is_some_and(|r| r.is_success()), "{out}");
    assert_eq!(out.effects().near_paid(DESK, ISSUER).as_yoctonear(), 0, "{out}");
    assert!(out.events().is_empty(), "{out}");
    assert_eq!(balance(&sim, ALICE), near(10));
    assert_eq!(pending(&sim, ALICE), 0);
    assert_eq!(total(&sim), near(10));
    sim.findings().assert_none();
}

#[test]
fn a_failed_issue_by_fault_gives_the_amount_back() {
    let mut sim = funded();
    let out = redeem(&mut sim, ALICE, &tickets(1, 4), near(1))
        .inject(Receipts::callback("on_issued"), Fault::PromiseFailed)
        .transact();
    assert!(out.receipt("on_issued").is_some_and(|r| r.is_success()), "{out}");
    assert_eq!(balance(&sim, ALICE), near(10));
    assert_eq!(pending(&sim, ALICE), 0);
    assert_eq!(total(&sim), near(10));
    sim.findings().assert_none();
}

#[test]
fn the_largest_batch_settles() {
    // 64 tickets of 64 bytes: the most `redeem` accepts, and the most bytes
    // `on_issued` must parse and log inside its own budget.
    let mut sim = funded();
    let t = tickets(64, 64);
    let out = redeem(&mut sim, ALICE, &t, near(2)).transact();
    out.assert_success();
    assert!(out.receipt("on_issued").is_some_and(|r| r.is_success()), "{out}");
    assert_eq!(out.effects().near_paid(DESK, ISSUER).as_yoctonear(), near(2), "{out}");
    assert_eq!(out.events().len(), 1, "{out}");
    assert_eq!(out.events()[0]["data"][0]["tickets"], json!(t));
    assert_eq!(balance(&sim, ALICE), near(8));
    assert_eq!(pending(&sim, ALICE), 0);
    assert_eq!(total(&sim), near(8));
    sim.findings().assert_none();
}

#[test]
fn sixty_four_short_tickets_are_accepted_and_sixty_five_refused() {
    let mut sim = funded();
    redeem(&mut sim, ALICE, &tickets(64, 2), near(1)).transact().assert_success();
    assert_eq!(balance(&sim, ALICE), near(9));
    let out = redeem(&mut sim, ALICE, &tickets(65, 2), near(1)).transact();
    assert!(format!("{:?}", out.assert_failure()).contains("ticket count out of range"), "{out}");
    let out = redeem(&mut sim, ALICE, &[], near(1)).transact();
    assert!(format!("{:?}", out.assert_failure()).contains("ticket count out of range"), "{out}");
    assert_eq!(balance(&sim, ALICE), near(9));
    sim.findings().assert_none();
}

#[test]
fn a_sixty_four_byte_ticket_is_accepted_and_sixty_five_refused() {
    let mut sim = funded();
    redeem(&mut sim, ALICE, &tickets(1, 64), near(1)).transact().assert_success();
    assert_eq!(balance(&sim, ALICE), near(9));
    let out = redeem(&mut sim, ALICE, &tickets(1, 65), near(1)).transact();
    assert!(format!("{:?}", out.assert_failure()).contains("ticket too long"), "{out}");
    assert_eq!(balance(&sim, ALICE), near(9));
    sim.findings().assert_none();
}

#[test]
fn redeem_of_zero_is_refused() {
    let mut sim = funded();
    let out = redeem(&mut sim, ALICE, &tickets(1, 4), 0).transact();
    assert!(format!("{:?}", out.assert_failure()).contains("redeem must be positive"), "{out}");
    assert!(sim.calls_to(ISSUER).is_empty());
}

#[test]
fn redeem_beyond_balance_is_refused() {
    let mut sim = funded();
    let out = redeem(&mut sim, ALICE, &tickets(1, 4), near(11)).transact();
    assert!(format!("{:?}", out.assert_failure()).contains("not enough balance"), "{out}");
    assert_eq!(balance(&sim, ALICE), near(10));
}

#[test]
fn on_issued_is_private() {
    let mut sim = funded();
    let out = sim
        .call(ALICE, DESK, "on_issued")
        .args_json(json!({ "owner": ALICE, "tickets": ["x"], "amount": "0" }))
        .transact();
    let f = out.assert_failure();
    assert!(format!("{f:?}").contains("is private"), "{f:?}\n{out}");
}

#[test]
fn the_largest_batch_leaves_on_issued_a_margin() {
    // `on_issued` is the only way out of pending, so its fixed budget must
    // cover the largest batch with room to spare, not just barely.
    let mut sim = funded();
    let out = redeem(&mut sim, ALICE, &tickets(64, 64), near(2)).transact();
    out.assert_headroom("on_issued", Gas::from_teragas(1));
    sim.findings().assert_none();
}

#[test]
fn the_largest_batch_of_quoted_tickets_settles() {
    // 64 tickets of 64 `"`: each byte is escaped in the logged event, so the
    // callback parses and logs twice the bytes it is budgeted by.
    let mut sim = funded();
    let t: Vec<String> = (0..64).map(|_| "\"".repeat(64)).collect();
    let out = redeem(&mut sim, ALICE, &t, near(2)).transact();
    assert!(out.receipt("on_issued").is_some_and(|r| r.is_success()), "{out}");
    assert_eq!(out.effects().near_paid(DESK, ISSUER).as_yoctonear(), near(2), "{out}");
    assert_eq!(balance(&sim, ALICE), near(8));
    assert_eq!(pending(&sim, ALICE), 0, "the amount is stuck in pending: {out}");
    assert_eq!(total(&sim), near(8));
    sim.findings().assert_none();
}
