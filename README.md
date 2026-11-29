# AXI4 Memory Slave IP: from spec to sign-off

An AXI4 (full) slave IP taken through **every phase of an industrial design-verification flow**: specification, verification plan, synthesizable RTL, SystemVerilog assertions, formal verification, a UVM environment for Questa (with RAL), functional and code coverage, a parallel regression with triage, a **debug lab of 16 injected bugs**, **AI-assisted triage and coverage closure**, and a sign-off checklist.

```
            +-------------------------- axi4_mem_slave ---------------------------+
 AW ------->| [AW FIFO] --> wr_ctrl ----+--> SRAM (4 KB, byte enables)           |
 W  ------->|                 |         +--> CSR  (ID, CTRL, STATUS, counters)   |
 B  <-------|  <--------------+                                                  |
 AR ------->| [AR FIFO] --> rd_ctrl <---+--- SRAM / CSR                          |
 R  <-------|  <--------------+                                                  |
            +---------------------------------------------------------------------+
  INCR / WRAP / FIXED, 1-256 beats, narrow + unaligned, WSTRB, IDs,
  outstanding transactions, DECERR / SLVERR rules, write-protect, sticky status
```

## Phases → where to look

| # | Phase | Main files | Doc |
|---|---|---|---|
| 0 | Learning path | - | [docs/00](docs/00_learning_path.md) |
| 1 | Specification | - | [docs/01](docs/01_spec.md) |
| 2 | Verification plan | `vplan/vplan.csv` (31 rows) | [docs/02](docs/02_verification_plan.md) |
| 3 | RTL | `rtl/` | [docs/03](docs/03_rtl_design.md) |
| 4 | Assertions + formal | `sva/`, `formal/` | [docs/04](docs/04_assertions_formal.md) |
| 5 | UVM environment | `tb/uvm/` (agent, env, RAL, 8 sequences, 17 tests) | [docs/05](docs/05_uvm_environment.md) |
| 6 | Coverage | `tb/uvm/env/axi4_coverage.svh` | [docs/06](docs/06_functional_coverage.md) |
| 7 | Regression | `scripts/regress.py`, `regression/` | [docs/07](docs/07_regression.md) |
| 8 | Debug | `debug_lab/` (16 bugs + solutions) | [docs/08](docs/08_debug_methodology.md) |
| 9 | AI acceleration | `ai/` | [docs/09](docs/09_ai_acceleration.md) |
| 10 | Sign-off | `signoff/`, `scripts/signoff_report.py` | [docs/10](docs/10_signoff.md) |

## Quick start

```bash
# license-free (Verilator / Yosys / slang)
make lint                                   # Verilator -Wall
make smoke                                  # directed TB + all assertions
make synth                                  # Yosys
make sv_check UVM_SRC=<uvm-core>/src        # full UVM elaboration with slang

# Questa
make sim TEST=axi4_smoke_test SEED=1
make sim TEST=axi4_rand_test SEED=42 COV=1 PLUSARGS="+KNOB_NUM_TXN=1000"
make gui TEST=axi4_err_test
make regress SUITE=nightly JOBS=8 COV=1
python3 ai/triage.py regress_out/latest/results.json

# formal (Tabby CAD / SymbiYosys)
sby -f formal/axi4_mem_slave_verific.sby    # concurrent SVA (Verific)
sby -f formal/axi4_mem_slave_oss.sby        # open-source front-end

# debug lab
make bug_list ; make bug BUG=04 ; make smoke ; make bug_revert
```

## Verification status: what has actually been run

The repository was built and checked in a Linux container **without a Questa license**. Each item below states exactly how far it was verified.

| Item | How it was verified | Result |
|---|---|---|
| RTL lint | Verilator 5.020 `-Wall`, 3 parameter sets | clean |
| RTL synthesis | Yosys 0.33 | clean, no latches |
| Smoke TB + protocol checker + white-box SVA | Verilator 5.020 `--timing --assert`, 5 seeds | **PASS**, 622 checks/run |
| Formal: slave protocol properties | ABC `bmc3`, 20 cycles; then ABC `pdr` | **no CEX; proved unbounded (PDR, 118 s)** |
| Formal: end-to-end data integrity (symbolic address) | ABC `bmc3` | **no CEX up to 13 cycles** |
| Formal: concurrent-SVA flow (Verific) | slang compile only | not run: needs Tabby CAD |
| UVM environment (agent, env, RAL, 8 sequences, 17 tests) | **slang full elaboration** vs. Accellera UVM | 0 errors. **Not simulated** (no UVM simulator available) |
| Regression runner + triage | end-to-end with a fake simulator (PASS / FAIL / assertion-only FAIL) | works; 25 failures → 2 clusters |
| Coverage advisor | sample `vcover`-format report | works |
| Debug lab | each RTL bug applied + smoke run | 10/12 RTL bugs caught by smoke (09 and 15 explained in docs/08); TB-bug patches apply and compile |
| AI LLM layer (`--llm`) | code path not exercised (no API key in the build environment) | offline fallback tested |

**Your first Questa run is the real UVM bring-up.** Expect a few fixes; docs/08 explains how to approach them. Real bugs found while building this (TB race, static lifetime, formal harness aliasing, a too-weak assertion) are written up in docs/04 and docs/08.

## Repository map

```
rtl/            synthesizable RTL + file list + lint waivers
sva/            protocol checker (black box), white-box SVA, bind
formal/         OSS harness (immediate asserts) + Verific top (concurrent SVA) + .sby
tb/smoke/       directed non-UVM TB (any simulator)
tb/uvm/         agent / env (scoreboard, coverage, RAL) / seq / test / top
regression/     suites (smoke, nightly, full, cdg)
scripts/        regress.py, sv_check.py, signoff_report.py
ai/             triage, coverage advisor, CDG loop, spec->plan, prompts, llm.py
debug_lab/      16 bug patches, catalog, solutions, inject.py
signoff/        checklist, waivers, coverage exclusions
sim/questa/     wave.do
docs/           00-10
```

## CV bullets (use them once you have run and extended the project yourself)

- Specified, designed and verified an **AXI4 slave memory IP** (INCR/WRAP/FIXED bursts up to 256 beats, narrow/unaligned transfers, outstanding transactions, error responses, CSR block) from spec to sign-off.
- Built a **UVM environment for Questa**: a pipelined multi-channel master agent, a scoreboard with a per-byte history window for correct checking of concurrent read/write hazards, a **RAL model** with explicit prediction, 6 covergroups, and knob-driven constrained-random stimulus.
- Wrote a reusable **SVA AXI4 protocol checker** (35 rules, 11 covers) plus 19 white-box assertions via bind; **proved the slave protocol properties unbounded** (ABC PDR) and bounded-checked end-to-end data integrity with a symbolic-address formal harness.
- Developed a **Python regression and triage flow**: parallel Questa runs, coverage merge, failure-signature clustering, and a **coverage-directed generation loop** that tunes stimulus knobs from coverage holes, with an optional LLM layer for root-cause hypotheses.
- Created a **debug lab of 16 RTL and testbench bugs** with a documented debug methodology; used it to measure which checks catch which bug classes.

## License

MIT, see [LICENSE](LICENSE).
