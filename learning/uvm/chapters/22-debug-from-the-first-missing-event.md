# 22  Debug from the first missing event

[Previous](21-reset-draining-and-end-of-test-races.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](23-reuse-migration-and-regression-sign-off.md)

A failing comparison is often the last symptom. Reconstruct the chain from request creation to response retirement. Log one row per boundary with time, instance, reset generation, direction, address, expected value, actual value and ID. Start with the last boundary where expected and actual agree. Add focused instrumentation only around the next one.

```mermaid
flowchart TD
 A["Test stopped progressing"] --> B{"Time advances?"}
 B -->|No| C["Check zero-time loops"]
 B -->|Yes| D{"Expected requests seen?"}
 D -->|No| E["Trace grants and reset"]
 D -->|Yes| F{"Responses arrived?"}
 F -->|No| G["Inspect DUT and driver"]
 F -->|Yes| H["Inspect matching and objections"]
```

**A hang at time zero.** A forever loop calls try_get on an empty FIFO, immediately retries and never blocks. An HDL watchdog scheduled for 1 ms cannot run if time is stuck. Use a blocking get for a dedicated consumer, or wait on a relevant clock or event when polling. A separate wall-clock limit protects the regression. A time-zero exit instead suggests no active objection, no selected test, or an early fatal.

**A FIFO returns 0x6B instead of 0x2A.** Check successful pushes and failed attempts. Build the expected queue by hand. After 0x2A, 0x6B and a rejected 0xEE, its head is 0x2A. If the first accepted pop already shows 0x6B on the pins, inspect the DUT read index and data mux. If the pins show 0x2A, inspect monitor timing, saved handles and checker matching. Lab 4 makes this distinction observable.

| Suspect | First low-cost diagnostic |
| --- | --- |
| Wrong test or overrides | Check selected test, topology and actual object type |
| Lost configuration | Trace the first set/get, type and effective scope |
| Hung sequence | Trace before and after grant, pull, acknowledgement and response |
| Running clock, no finish | Find objection owner and oldest outstanding operation |
| Different failure on replay | Restore build, seed, exact arguments and object construction order |

In a DPI-enabled reference implementation try `+UVM_TESTNAME=smoke_test +UVM_VERBOSITY=UVM_HIGH`. Add `+UVM_PHASE_TRACE`, `+UVM_OBJECTION_TRACE`, `+UVM_CONFIG_DB_TRACE` or `+UVM_DUMP_CMDLINE_ARGS` selectively. Check support against your [implementation](https://github.com/accellera-official/uvm-core/blob/main/README.md) and its [trace options](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_cmdline_processor-svh.html). The supplied no-DPI bench uses `run_test("learning_test")` and simulator-native `+LAB=N` and `+FAULT`.

## Interview practice

**Q169 · How would you debug an intermittent FIFO mismatch from waveforms?**  [Reported at Google](https://www.jointaro.com/interviews/companies/google/experiences/design-verification-engineer-bengaluru-july-1-2025-no-offer-positive-b0f3046a/)

<details>
<summary>Show answer</summary>

Replay the failing seed. Record accepted pushes and pops, including flags, reset and simultaneous events. Derive the queue before each operation. Compare at the specified read latency and locate the first divergence between stimulus, pins, monitor and model.

</details>

**Q170 · Describe a difficult verification corner case you isolated.**  [Reported at Qualcomm](https://www.jointaro.com/interviews/companies/qualcomm/experiences/dv-engineer-santa-clara-ca-august-7-2025-accepted-offer-positive-caf303b5/)

<details>
<summary>Show answer</summary>

Use an example you actually ran. State the requirement, stimulus, first incorrect edge, competing hypotheses, change and regression evidence. For practice reproduce Lab 2 and show why comparing only completed accesses misses the defect.

</details>

**Q171 · A simulation runs forever at zero time. Which timeout catches it?**

<details>
<summary>Show answer</summary>

An external wall-clock timeout can stop it. Simulation-time watchdogs need time to advance. Inspect repeated nonblocking calls, missing event controls, zero-delay loops and combinational oscillation.

</details>

**Q172 · Why can increasing verbosity change a failure?**

<details>
<summary>Show answer</summary>

Formatting arguments can execute side effects, or an existing scheduling race can become visible when instrumentation changes. Keep report expressions free of state changes and synchronize on protocol events.

</details>

**Q173 · All objections dropped yet a sequence was still waiting. What happened?**

<details>
<summary>Show answer</summary>

UVM can end the phase and kill remaining phase threads. The owner should hold the phase until required activity and checking finish, with explicit bounded cleanup.

</details>

**Q174 · Which seed reproduces a random failure across simulators?**

<details>
<summary>Show answer</summary>

A numeric seed alone cannot guarantee that. Freeze the tool, build, libraries, process structure, arguments and seed. Save the actual transaction stream for cross-tool replay.

</details>

**Q175 · Why can a checker see a duplicate transaction at the same timestamp?**

<details>
<summary>Show answer</summary>

Look for two monitor instances, duplicate analysis paths, one object retained twice or two callbacks for the same completion. Include component path, a publication counter and transaction key in the log.

</details>

**Q176 · How do you reduce a 100000-cycle failure without hiding it?**

<details>
<summary>Show answer</summary>

Replay the exact traffic and remove chunks while retaining reset history and the causal dependencies. Keep the same first failing invariant. Reproduce on the original workload after fixing it.

</details>

---

[Previous](21-reset-draining-and-end-of-test-races.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](23-reuse-migration-and-regression-sign-off.md)
