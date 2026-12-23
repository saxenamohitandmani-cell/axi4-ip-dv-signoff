# SystemVerilog UVM labs

[Study guide](../README.md) · [Worksheet](worksheet.md) · [Solutions](solutions.md) · [Results](evidence/results.csv) · [Full lab archive](../UVM_Labs.zip)

Run the commands below from this directory. The repository includes the pin CSVs and simulator logs. The archive also contains the sampled VCD files. A new run generates fresh VCDs locally.

Seven experiments use the same APB peripheral. Each has a normal run and one deliberately faulty variant. Treat the injected variants as tests of the verification environment. A broken checker that reports zero errors on those variants fails the experiment.

## Start in ten minutes with no EDA installation

1. In `worksheet.md` choose Lab 2 and read its requirement.
2. Open `evidence/02_wait_normal.csv` and `evidence/02_wait_fault.csv`. Compare 45, 55 and 65 ns. Mark which edges complete a transfer. Predict whether a scoreboard that uses completed writes will detect the change.
3. Search `evidence/02_wait_fault.log` for `[APB_HOLD]`. Inspect the paired drive and monitor code in `agent.svh`. Name a second check that could catch this fault.
4. Use `solutions.md` after each attempt. Leave the supplied evidence intact so you can compare your own runs against it.
5. With Python 3.9 or newer, `python3 coverage.py` analyzes the normal cases in the supplied evidence. It needs only the standard library.

## File map

| File | Purpose |
| --- | --- |
| tb.sv | Single compilation entry for lab code. Includes the DUT, interface and class files. Provides clock, initial reset, a watchdog and rising-edge pin samples. |
| apb.sv | Peripheral, interface and deliberately selectable RTL faults |
| agent.svh | Item, constrained fields, copy hook, configuration, driver, monitor and active/passive agent |
| checks.svh | Independent expected model, checker, CTRL register model, adapter and environment |
| scenarios.svh | Base and specialized sequences, scenarios and learning_test |
| build.sh, run.py | Build once and execute a fresh process per case |
| coverage.py, coverage_results.txt | Derive the 12 directed-bin hits from completed bus samples and compare to the saved report |
| verification_plan.csv | Requirements, normal scenarios, negative checks, evidence and remaining work |
| evidence/results.csv | Machine-readable outcome for all 14 runs |
| evidence/NN_case_variant.* | Captured log, sampled pin CSV and corresponding VCD for each run |
| interview_cards.tsv | All 200 question/answer pairs. UTF-8, tab separated. Import with the first row as field names. Use Question and Answer as front and back. |

## Rebuild and run on Linux

Use an unpacked copy of [Accellera UVM](https://www.accellera.org/downloads/standards/uvm) **2020.3.2**. Set UVM_HOME to the directory containing src/uvm_pkg.sv. The archive contains no vendor library, compiler, simulator or compiled binary. The build was exercised with Verilator 5.054, GNU Make, a C++20 compiler, Python 3 and Z3 on PATH. Older Verilator builds can lack required UVM, constraint or build-option support. Check your local versions before debugging SV syntax. The build uses four jobs and may require over 1 GB of free disk space. Work in an extracted writable directory.

```bash
export UVM_HOME=/absolute/path/to/1800.2-2020.3.2
test -f "$UVM_HOME/src/uvm_pkg.sv"
verilator --version
z3 --version
bash build.sh
python3 run.py
```

The first line printed by the runner gives a fresh output directory. Use that exact directory in place of run-XXXX.

```bash
python3 coverage.py run-XXXX
python3 run.py --lab 5
./obj_dir/Vtb +LAB=5
./obj_dir/Vtb +LAB=5 +FAULT
```

The runner checks exit code, report totals, exact error IDs with multiplicity, and transaction and observation counts. It records warning counts. Read warnings separately. Two warnings are expected in the saved runs, NO_DPI_USED and NO_VISIT_CHECK. The direct +FAULT command intentionally prints UVM errors. Omit +FAULT entirely for a normal run. The test uses $test$plusargs, so +FAULT=0 would still enable injection.

Full regression acceptance requires seven successful normal runs with zero UVM_ERROR and zero UVM_FATAL, seven fault runs with the prescribed IDs and counts, no fatals, and coverage meeting the stated goals. A shell return of zero alone is insufficient. The coverage script reports hits and unexpected classes. It prints partial coverage if used on a subset. Check the final ratio manually. Rebuild after editing SV. To compare two existing builds, use `python3 run.py --binary /absolute/path/to/Vtb`. Each subprocess has a 20-second wall-clock limit.

For another simulator, select one compatible UVM package, provide its macro include path and the lab directory, compile tb.sv with SystemVerilog enabled, elaborate tb and pass +LAB=1 through +LAB=7 and optionally +FAULT. The included files should appear once in the compilation. This is a porting outline. The runner expects Verilator log formatting. A vendor flow and DPI-enabled build have not been validated.

## Contract to verify

All byte offsets are eight bits. The data bus is 32 bits. Only whole-word aligned requests are generated. A transfer completes at a rising edge where rst_n, sel, enable and ready are high, including transfers rejected with err. A setup and one access wait precede every completion. The driver changes controls at falling edges, idles between transfers and calls item_done after the monitor has published. The DUT applies successful writes on the accepting edge. A failed operation must leave storage unchanged in this particular peripheral.

| Offset | Name | Reset | Behavior |
| --- | --- | --- | --- |
| 0x00 | CTRL | 0 | Low eight bits RW. Upper bits read as zero. |
| 0x04 | FIFO | Empty | Two 8-bit entries. Push on valid write, pop on valid read. Reject overflow and underflow. |
| 0x08 | COUNT | 0 | Read current occupancy. Reject all writes. |
| 0x0C | FLAGS | 0x0F | Clear a bit by writing one in that position. Read without clearing. |
| Other aligned | Unmapped | — | Reject both directions. |

## Evidence and limits

Each CSV records the sampled edge in ns. Pin data and addresses are hexadecimal without a prefix. A value on an inactive bus can be stale. Treat rdata as meaningful only on an accepted successful read. The UVM timestamps in these logs are in ps, so 65000 corresponds to 65 ns. The VCD is a sampled-pin reconstruction in ns. It can be opened in GTKWave. It cannot establish delta-cycle ordering, unsampled glitches or internal state. Use native simulator waveform dumping for those questions.

The normal suite is mostly directed. Lab 7 constrains one random word address to the unmapped range and uses that same address twice. The recorded sample is 0x60. A different legal choice is expected under some seeds or simulators. Only CTRL uses RAL, with auto-prediction and a response copied into the original request. The other registers use a manual model. UVM_NO_DPI limits name checking and native backdoor access. The included scenarios cover only startup reset, one fixed wait and one initiator. The trace bins in coverage.py are an explicit teaching plan. No universal coverage, code coverage, full protocol compliance or commercial-simulator result is implied.

## Suggested extension

Change the DUT to support configurable zero, one and three waits. First predict which existing checker will fire even for correct new behavior. Replace the fixed wait expectation with a policy supplied through the agent configuration. Check held controls on every wait and preserve the acceptance rule. Add an intentional last-wait mutation, a timeout case, coverage for latency by direction and one regression check with the original setting.
