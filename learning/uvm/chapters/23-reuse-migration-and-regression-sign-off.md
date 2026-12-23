# 23  Reuse, migration and regression sign-off

[Previous](22-debug-from-the-first-missing-event.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](24-seven-reproducible-uvm-labs.md)

A block test may actively drive a bus. At SoC level firmware or another master often owns it. Retain passive observation and checking, move address translation into maps and parameterize clock, reset, interrupt and ordering assumptions. Keep one driver for each signal it owns. The [OpenTitan DV methodology](https://opentitan.org/book/hw/dv/sv/dv_lib/index.html) and [common IP environment](https://opentitan.org/book/hw/dv/sv/cip_lib/index.html) illustrate reusable verification infrastructure in an open project.

| Concern | Block | Subsystem or SoC |
| --- | --- | --- |
| Initiator | Local sequence and active agent | Firmware or upstream agent |
| Checking | Local addresses, one reset domain | Translated addresses, source context and reset generations |
| Register path | Local map and one adapter | Selected top-level map with independent observation of other initiators |
| Debug | Full short waveform | Triggered windows, counters and transaction IDs |
| Coverage | Interface behaviors | Cross-feature interactions, concurrency and system recovery |

**Select the transport level.** A monitor broadcast is a TLM-1 analysis operation. A FIFO's blocking get is useful when a worker must wait. For an abstract memory model, TLM-2 sockets connect initiators and targets. A generic payload can describe command, address, data, byte enables and response status. A blocking b_transport task models a transaction with a delay argument. Nonblocking transport uses forward and backward functions, phase and synchronization status. Define payload lifetime until completion and agree which side accounts for annotated time. It is easy to charge latency twice. The [transport API](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/tlm2/uvm_tlm2_ifs-svh.html) is a starting point. Confirm any SystemC-specific facilities separately.

**Migrate a bench methodically.** Inventory vendor extensions and compile exactly one library. Compare [the 1.2 guide](https://accellera.org/images/downloads/standards/uvm/uvm_users_guide_1.2.pdf#page=52) against [the IEEE standard](https://standards.ieee.org/ieee/1800.2/7567/) and [the implementation notes](https://github.com/accellera-official/uvm-core/blob/main/README.md). Audit direct base-class construction, deprecated APIs, field automation flags, configuration, sequences, pack/unpack layout and assumptions about DPI. Where practical, use explicit config gets. Re-run smoke, negative, reset, prediction and seed-replay tests. Compare transactions and outcomes even when the report text changes.

**Regression algorithm.** Identify a requirement and an observable acceptance event. Attach a checker, a positive test and a test that deliberately breaks the requirement. Link a coverage bin, record seeds and archive provenance. Sort failures by earliest stable signature, then sample individuals before merging duplicates. For an uncovered bin check reachability, stimulus, observation and sampling in that order. Resolve exceptions with a reason and owner. Re-run unaffected tests after each repair.

A large simulation may spend time in log formatting, repeated configuration searches, unbounded queues, wave recording and object copying. Profile before optimizing. Cache configuration during construction, sample useful coverage at the right event and bound history. For emulation, move timed pin operations into a synthesizable transactor and exchange batches with host-side classes. Preserve reset and completion semantics.

## Interview practice

**Q177 · How would you turn a protocol specification into a verification plan?**  [Reported at Meta](https://www.jointaro.com/interviews/companies/meta/experiences/design-verification-engineer-united-states-november-1-2023-accepted-offer-positive-677c5a11/)

<details>
<summary>Show answer</summary>

Split it into testable requirements. Define acceptance, observability, independent expected behavior, legal positive and error cases, checkers and coverage. Link each to a test, identify assumptions and require evidence for exclusions.

</details>

**Q178 · How do you reuse sequences across block and SoC levels?**

<details>
<summary>Show answer</summary>

Separate intent from transport. Reuse a register operation or transaction generator with an injected sequencer or access service. Remap addresses and replace unavailable bus ownership with a supported system path.

</details>

**Q179 · Does a passive agent still need configuration?**

<details>
<summary>Show answer</summary>

Yes. Its monitor needs the correct interface, clock, reset, feature enables, addressing and sampling rules. Remove active-only construction and connection dependencies.

</details>

**Q180 · When would you use TLM-2 instead of an analysis port?**

<details>
<summary>Show answer</summary>

Use transport when a model needs a request, return status and timing contract. Use analysis for read-only delivery of observations to any number of subscribers without waiting for them to consume work over time.

</details>

**Q181 · What is the risk of migrating with a vendor package plus a second source library?**

<details>
<summary>Show answer</summary>

Duplicate definitions or inconsistent type identities can break factory registration, parameter types and config lookup. Select one coherent package, macro set, DPI build and simulator setup.

</details>

**Q182 · How would you investigate a regression that became twice as slow?**

<details>
<summary>Show answer</summary>

Normalize simulated cycles and transactions, compare seeds and builds, profile execution and memory, then isolate verbosity, waveform dumping, coverage, object allocation and solver costs one factor at a time.

</details>

**Q183 · What do you require before accepting a coverage exclusion?**

<details>
<summary>Show answer</summary>

A precise requirement or configuration reason, evidence of inapplicability or unreachability, scope, review and a way to revisit it when parameters change. A difficult seed is insufficient.

</details>

**Q184 · Can a green nightly regression still be broken?**

<details>
<summary>Show answer</summary>

Yes. Check for missing tests, early termination, a disconnected monitor, suppressed reports, a stale binary or zero transactions. Require evidence of completion, meaningful counts and periodic fault-detection tests.

</details>

---

[Previous](22-debug-from-the-first-missing-event.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](24-seven-reproducible-uvm-labs.md)
