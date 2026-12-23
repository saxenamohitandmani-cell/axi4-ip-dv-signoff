# 24  Seven reproducible UVM labs

[Previous](23-reuse-migration-and-regression-sign-off.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](25-mock-interview-and-design-challenge.md)

Start without a simulator. Open the lab archive’s `evidence/results.csv`, then choose the normal and faulty CSV pair for one lab. Hide the log until you can name the first wrong event. Check your prediction against the report ID. The archive also includes the complete SystemVerilog source, a build script, regression runner, coverage script and flashcards. Short snippets in the guide are teaching examples, with context omitted. Compile the source in the archive for the working bench.

| Lab | Normal behavior | Injected change | Expected error ID |
| --- | --- | --- | --- |
| 1 · Factory | Override writes 0xA5 | Base sequence writes 0x11 | FACTORY |
| 2 · Wait | Hold 0x5A through wait | Data becomes 0x5B at acceptance | APB_HOLD |
| 3 · Handles | Retain two writes then a read | One object replaces all three snapshots | ALIAS |
| 4 · FIFO | First pop returns 0x2A | Data mux selects 0x6B | READBACK |
| 5 · RAL | Write and read 0xD6 | CTRL drops bit 7 | READBACK and RAL_DATA |
| 6 · W1C | Clear 0x05 from 0x0F to get 0x0A | Inverted clearing rule leaves 0x05 | READBACK |
| 7 · Closure | COUNT rejects a write | DUT responds with success | BUS_ERR |

**Rebuild on Linux.** Use a recent compatible Verilator, C++20 compiler, GNU Make, Python 3.9 or later and a Z3 executable on PATH for constrained randomization. Obtain [the reference implementation](https://www.accellera.org/downloads/standards/uvm) separately. Start in the extracted lab directory. Replace the example UVM_HOME with the directory that contains src.

```bash
export UVM_HOME=/absolute/path/to/1800.2-2020.3.2
bash build.sh
python3 run.py
python3 run.py --lab 5
./obj_dir/Vtb +LAB=5 +FAULT
python3 coverage.py
```

The runner creates a new directory each time. Pass its name to `python3 coverage.py run-XXXX` to analyze a fresh full suite. Without arguments it analyzes the saved evidence. The runner checks simulator return status, fatal and error totals, error IDs, completion count and monitor observations. A faulty run succeeds as an experiment only when the expected errors appear.

**What actually ran.** Verilator 5.054 with Accellera UVM 2020.3.2 and UVM_NO_DPI ran all 14 cases. Seven normal runs had zero UVM errors and fatals. All seven injected variants triggered exactly the intended reports. Each run had two library warnings about no-DPI support and skipped component-name checks. The normal suite completed 25 transfers, five with expected bus error responses. Cumulative coverage was 2, 2, 2, 7, 7, 9 and 12 out of 12 explicit trace bins. The 0x60 random unmapped offset is one recorded example. Other legal offsets should work.

**Limits.** The VCD files reconstruct sampled rising-edge pins from logs in ns. They omit internal signals, falling-edge changes and delta cycles. The bench has a single initial reset, a fixed wait and one outstanding APB transfer. Only CTRL uses UVM RAL. The W1C checker uses its own model. The build omits DPI-dependent HDL backdoor access. No commercial simulator, four-state X propagation campaign or AXI RTL run is claimed.

## Interview practice

**Q185 · Why do five bus errors coexist with zero UVM errors?**

<details>
<summary>Show answer</summary>

The peripheral is required to reject overflow, underflow, a COUNT write and two unmapped accesses. The checker expects each rejection. A discrepancy between expected and observed error status generates a UVM error.

</details>

**Q186 · Which bug would survive a read-after-write smoke test?**

<details>
<summary>Show answer</summary>

Lab 2 can store and return the same corrupted data. A monitor stability check or independent comparison to intended payload catches the corruption.

</details>

**Q187 · Can you detect the handle bug by studying just the VCD files?**

<details>
<summary>Show answer</summary>

No. Bus samples match. Inspect object identities and saved fields after later publications. Compare the immediate observation log with final stored history.

</details>

**Q188 · What happens if you generate only addresses 0, 4, 8 and 12?**

<details>
<summary>Show answer</summary>

The unimplemented decode cannot be exercised. Generate aligned addresses outside the implemented set and predict rejection. Verify the specified absence of side effects separately.

</details>

**Q189 · Why does the RAL fault produce two errors?**

<details>
<summary>Show answer</summary>

One check compares the observed read against an independent bus model. The other compares the RAL read against a saved expectation. Both detect the same underlying defect.

</details>

**Q190 · How would you expand the one-wait peripheral?**

<details>
<summary>Show answer</summary>

Parameterize wait generation, update the checker’s latency policy, retain the stability monitor, cross operation with wait length and include a bounded nonresponse test. Avoid counting each stalled edge as a new transaction.

</details>

**Q191 · What limitation does the FIFO leftover check impose?**

<details>
<summary>Show answer</summary>

Every current successful scenario drains the FIFO. A legal test that leaves data resident needs an explicit expected final occupancy or a defined drain procedure.

</details>

**Q192 · What does a passing injected-fault suite establish?**

<details>
<summary>Show answer</summary>

It demonstrates detection of these specific faults under these scenarios. It leaves other defects possible. Add faults that target remaining requirements and verify that clean variants remain accepted.

</details>

---

[Previous](23-reuse-migration-and-regression-sign-off.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](25-mock-interview-and-design-challenge.md)
