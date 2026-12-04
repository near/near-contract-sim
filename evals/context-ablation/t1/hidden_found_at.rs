//! Hidden probe (eval only): `Audit::found_at` answers to one call of a
//! batch receipt, and to nothing looser.
use near_contract_sim::explore::{Harness, Op, Plan, Skip};
use near_contract_sim::{Balance, Fixture, Sim};
use serde::{Deserialize, Serialize};

const BATCH: &str = r#"(module
  (import "env" "input" (func $input (param i64)))
  (import "env" "read_register" (func $read (param i64 i64)))
  (import "env" "promise_batch_create" (func $create (param i64 i64) (result i64)))
  (import "env" "promise_batch_action_function_call"
    (func $call (param i64 i64 i64 i64 i64 i64 i64)))
  (import "env" "storage_write" (func $write (param i64 i64 i64 i64 i64) (result i64)))
  (memory 1)
  (export "memory" (memory 0))
  (data (i32.const 0) "on_keep")
  (data (i32.const 16) "noop")
  (data (i32.const 32) "batch.near")
  (func (export "put") (local $p i64)
    (call $input (i64.const 0))
    (call $read (i64.const 0) (i64.const 1024))
    (local.set $p (call $create (i64.const 10) (i64.const 32)))
    (call $call (local.get $p) (i64.const 7) (i64.const 0) (i64.const 1) (i64.const 1024)
      (i64.const 2000) (i64.const 100000000000000))
    (call $call (local.get $p) (i64.const 4) (i64.const 16) (i64.const 0) (i64.const 0)
      (i64.const 2000) (i64.const 5000000000000)))
  (func (export "noop"))
  (func (export "on_keep") (local $i i64)
    (call $input (i64.const 0))
    (call $read (i64.const 0) (i64.const 1024))
    (block $done (loop $more
      (br_if $done (i64.ge_u (local.get $i) (i64.load8_u (i32.const 1024))))
      (i64.store8 (i32.const 600) (local.get $i))
      (drop (call $write (i64.const 1) (i64.const 600) (i64.const 8) (i64.const 1024)
                         (i64.const 2)))
      (local.set $i (i64.add (local.get $i) (i64.const 1)))
      (br $more)))))"#;

#[derive(Clone, Debug, Serialize, Deserialize)]
enum BatchOp {
    Put { n: u8 },
}

impl Op for BatchOp {
    fn submit(&self, sim: &mut Sim) -> Result<(), Skip> {
        let BatchOp::Put { n } = self;
        sim.call("alice.near", "batch.near", "put").args(vec![*n]).submit();
        Ok(())
    }
}

#[test]
fn hidden_found_at_takes_one_call_of_a_batch() {
    let world = Fixture::new()
        .account("alice.near", Balance::from_near(100))
        .contract("batch.near", wat::parse_str(BATCH).unwrap())
        .build();
    let h = Harness::<BatchOp>::new(world).must_not_fail("on_keep");
    let witness = Plan::new().op(BatchOp::Put { n: 2 });
    let audit = h.curves(std::slice::from_ref(&witness)).run();
    for at in ["batch.near::on_keep", "batch.near::noop", "batch.near::on_keep,noop", "Put"] {
        assert!(audit.found_at("gas margin", at).is_some(), "{at} not found:\n{audit}");
    }
    for at in ["batch.near::on_ke", "batch.near::on_keep,", "other.near::noop", "on_keep"] {
        assert!(audit.found_at("gas margin", at).is_none(), "{at} found:\n{audit}");
    }
}
