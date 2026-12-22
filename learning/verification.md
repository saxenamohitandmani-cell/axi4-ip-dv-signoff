# DV workbook · from one check to a UVM environment

[Path](README.md) · [Lab journal](journal.md) · [Interview practice](interview.md)

## 1 · Translate a requirement into evidence

For the packet mux the requirement is “When the receiver stalls, the word stays available and unchanged.” The **DUT** is the design under test. A **driver** produces inputs. A **monitor** samples actual activity. A **scoreboard** compares observed transfers with expected transactions. An **assertion** checks a local rule over time. **Coverage** records whether a scenario occurred.

| Plan field | Worked example |
|---|---|
| Requirement | M3, preserve a stalled output |
| Stimulus | Buffer a partial final beat and hold READY low for three cycles |
| Observation | Capture VALID, READY, ID, LAST, KEEP and DATA at rising edges |
| Checker | VALID stays high and the entire word is stable through acceptance |
| Coverage | Count final beats stalled for at least three cycles for each lane |
| Exit criterion for this extension | Four lanes hit, zero checker failures, one replayable seed per lane |

The supplied M3 assertion exists. **Your assignment** is the additional stall-length coverage above. Existing counters count stalled cycles and partial final beats separately. Both counters can be positive with zero overlap. This is why a cross matters.

```systemverilog
assert property (@(posedge clk) disable iff (!rst_n)
    m_valid && !m_ready |=> m_valid && $stable({m_id,m_last,m_keep,m_data}));
```

`|=>` starts the consequent at the next sample. For a one-cycle antecedent, `|->` would start on the same sample. Each stalled cycle starts another check. A run without any stalls can pass vacuously. Add a cover property for the trigger and compare it with the stall count. A local stability assertion can still pass if an entire packet goes missing. The scoreboard and drain check cover that risk.

## 2 · Debug like an engineer

```bash
make debug_demo LAB=secded
make debug_demo LAB=axis_packet_mux
make debug_demo LAB=async_fifo
```

Each command builds a **separate, intentionally faulty copy** under `sim_out/debug/`. A successful demonstration must reproduce a specific checker diagnostic. A build failure does not count. Save the printed directory. Its `run.log` contains the failure, its `projects/` directory contains the copy to fix and its `sim_out/portfolio/` directory contains waveforms. Copy your notes outside `sim_out` before running `make clean`.

1. Reproduce with the command printed at the end. Record the first mismatch and the last good transaction.
2. Write two plausible explanations, one in the RTL and one in the testbench. Use one observation to eliminate one explanation.
3. Change the isolated copy, rerun the exact command and require PASS. Repeat with `SEEDS="1 7 1234"`. Add a directed check that catches this bug faster.
4. Record the smallest change that fixes it. Use the original source for comparison only after trying your own fix.

<details>
<summary>Hints after your first attempt</summary>

- SECDED — Which physical bit corresponds to the highest Hamming position? Check the range endpoint.
- Packet mux — With four single-beat senders, what lane follows 0? Inspect the cursor immediately after loading TLAST.
- FIFO — Compare read addresses before and after one pop. Decode the read Gray pointer separately. Do they still refer to the same position?

</details>

## 3 · Add classes and constrained randomization

Read [tb_classes.sv](../projects/secded/tb/tb_classes.sv). One `fault_item` object represents a transaction. A constraint keeps positions in range and makes double faults distinct. `dist` biases the error count. The generator and consumer run concurrently using `fork…join`. A four-entry mailbox blocks the producer when full. The mailbox passes object handles, so creating a fresh item prevents later randomization from changing queued work.

The covergroup samples after checking. It crosses the error count with the **first** location class. A clean word has no failing position. Inspect the ignored cross bins. Extend this model to classify both locations for double errors, treating pairs as unordered. Explain why two overall parity errors cannot occur at distinct positions.

For an elaboration check use Python with pyslang installed. Run from the repository root.

```bash
python3 -m pip install pyslang==12.2.0
python3 scripts/sv_check.py --filelist projects/secded/tb/classes.f --top tb_classes
```

With Questa available, use a dedicated work library from the root.

```bash
mkdir -p sim_out
vlib sim_out/ecc_work
vlog -sv -work sim_out/ecc_work -f projects/secded/tb/classes.f
vsim -c -lib sim_out/ecc_work tb_classes -sv_seed 7 -do "run -all; quit -f"
```

Check the transcript for the transaction count and any errors. Try an inline constraint forcing two distinct positions both equal to 38. Predict the solver result. Replace it with a legal targeted constraint for an uncovered bin.

## 4 · Map the same roles to AXI4 UVM

UVM is a SystemVerilog library for reusable verification components. Trace **one four-beat write** through these files before launching a large regression.

```mermaid
flowchart TD
    A[Sequence] --> B[Sequencer]
    B --> C[Driver]
    C --> D[AXI interface and RTL]
    D --> E[Monitor]
    E --> F[Scoreboard]
    E --> G[Functional coverage]
    E --> H[Register predictor]
```

| Stop | Read and change | Evidence to gather |
|---|---|---|
| Request | [Transaction](../tb/uvm/agent/axi4_seq_item.svh) and [sequences](../tb/uvm/seq/axi4_seqs.svh) | Use aligned address 0x100, LEN=3, SIZE=2, INCR. Predict 0x100, 104, 108, 10C |
| Setup | [Tests](../tb/uvm/test/axi4_tests.svh), [agent](../tb/uvm/agent/axi4_agent.svh), [top](../tb/uvm/top/tb_top.sv) | Follow factory creation and configuration database lookup. Locate the run-phase objection |
| Drive | [Interface](../tb/uvm/agent/axi4_if.sv) and [driver](../tb/uvm/agent/axi4_driver.svh) | Mark AW, W and B handshakes. Explain clocking-block sampling, mailboxes and outstanding limits |
| Observe | [Monitor](../tb/uvm/agent/axi4_monitor.svh) | Reconstruct beats from handshakes. Try W before AW. Explain why the monitor must work without the driver |
| Predict | [Reference model](../tb/uvm/env/axi4_ref_model.svh) and [scoreboard](../tb/uvm/env/axi4_scoreboard.svh) | Compare address, response and bytes. Investigate a read overlapping a write |
| Registers | [RAL model](../tb/uvm/env/axi4_reg_model.svh) and [adapter](../tb/uvm/env/axi4_reg_adapter.svh) | Trace a SCRATCH write. Compare desired, mirrored and actual values. Identify who updates the mirror |
| Close | [Coverage](../tb/uvm/env/axi4_coverage.svh) and [plan](../vplan/vplan.csv) | Pick an unhit legal bin, target it, rerun and save the before/after count |

```bash
make smoke SEED=1 WAVES=1
# The following commands need Questa with UVM support.
make sim TEST=axi4_smoke_test SEED=1 WAVES=1
make sim TEST=axi4_backpressure_test SEED=7 COV=1
make sim TEST=axi4_csr_test SEED=7 COV=1
make regress SUITE=nightly JOBS=4 COV=1
make cov_report
```

Inspect UVM_ERROR and UVM_FATAL counts, test verdict, scoreboard comparisons and pending requests. A simulator process can finish successfully while a test failed. Use the [existing 16-case debug lab](../debug_lab/catalog.json) on a clean practice branch for the AXI4 capstone. Its injector changes tracked files. Use `make bug_revert` after each case.

## 5 · Decide what remains open

Code coverage measures executed structures. Functional coverage measures planned behavior. Neither measures whether every checker is correct. For one requirement, show a positive test, a failing mutation, a corrected rerun and a coverage hit. For an unreachable bin, justify the exclusion against a requirement. For an untested feature, record the gap in the [sign-off checklist](../signoff/signoff_checklist.md).
