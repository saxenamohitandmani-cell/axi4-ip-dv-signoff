# 02 - Verification Plan

> Phase 2. The plan answers three questions before any testbench code exists:
> **what** must be verified, **how** each item is checked, and **how we know it was exercised**.
> The machine-readable version is [`vplan/vplan.csv`](../vplan/vplan.csv). Every row has an ID that appears in code comments, assertion names and coverage.

## 1. Strategy: which method for which risk

| Method | Used for | Why |
|---|---|---|
| **Constrained-random UVM + scoreboard** | data integrity, bursts, responses, concurrency | finds the scenarios nobody thought of |
| **Directed UVM sequences** | corners random reaches slowly (256 beats, 4 KB edge, wrap start on the last beat, each error cause) | cheap, deterministic |
| **SVA protocol checker** (black box) | every AXI handshake/ordering rule, at all times, in every test | a rule checked continuously beats a rule checked by one test |
| **SVA white box** (bind) | FIFO flags, FSM legality, counter rules, "no write on error" | fires at the root cause, not 500 cycles later |
| **Formal (SBY)** | protocol rules and data integrity for *all* inputs (bounded/unbounded) | random cannot prove absence of bugs |
| **RAL built-in sequences** | register reset values, access policies, memory walk | standard, generated, zero effort |
| **Code coverage** | finds RTL nobody exercised | a check that the plan is complete |
| **Lint + synthesis** | structural problems, latches, width bugs | before simulation even starts |

## 2. Features and checks

The 31 rows of `vplan.csv` are grouped below. The `check` column names the exact assertion or scoreboard check. The `coverage` column names the covergroup or cover property that proves the scenario happened.

| Group | Rows | Main risk |
|---|---|---|
| Handshake (VP-HS) | 4 | dropped VALID, unstable payload, READY depending on VALID |
| Ordering (VP-ORD) | 3 | wrong ID, early/late LAST, lost or duplicated responses, FIFO overflow |
| Bursts / sizes / addresses (VP-BURST, VP-SIZE, VP-ADDR, VP-STRB) | 8 | address arithmetic (wrap, narrow, unaligned), strobes |
| Data (VP-DATA) | 2 | corruption, read/write hazards |
| Errors (VP-ERR) | 6 | wrong response type, side effects of erroring bursts, no recovery |
| Registers (VP-CSR) | 5 | access policies, priorities, reset values |
| Reset / liveness / IDs | 3 | X after reset, deadlock |

## 3. Testbench architecture (summary; details in docs/05)

```
 tb_top
 ├── axi4_if ──────────────┬──────────── DUT axi4_mem_slave ── bind: axi4_mem_slave_sva
 │                         └──────────── axi4_protocol_checker
 └── uvm_test_top (axi4_*_test)
     └── env
         ├── agent (sequencer, pipelined master driver, monitor)
         ├── scoreboard  (reference memory with per-byte history, response model, CSR model)
         ├── coverage    (6 covergroups)
         └── RAL model + adapter + predictor (through a CSR filter)
```

## 4. Completion criteria (detailed in docs/10)

1. All P1 rows: check implemented, coverage at 100% (or a waiver reviewed and signed off).
2. Regression `nightly`: 100% pass on 3 consecutive runs with new seeds. `full`: 100% pass once.
3. Functional coverage 100% (minus waivers). Code coverage: statement/branch 100%, toggle ≥ 95%, FSM states and transitions 100% (minus waivers).
4. Every assertion has fired at least once in a debug-lab mutation run, which proves it is not dead code, and its covers are hit.
5. Formal: protocol BMC ≥ 20 cycles clean, data BMC ≥ 10 cycles clean, every cover reachable.
6. Open bugs: none at severity 1/2.

## 5. How to extend the plan (exercise)

Run `python3 ai/spec2vplan.py` to let Claude do a gap analysis of this plan against the spec. Then review its suggestions, and justify every row you accept or reject. A typical finding is that the counter wrap-around (2^32) is in the spec but has no test. Is it worth one, or should it be waived? Write down your reasoning.
