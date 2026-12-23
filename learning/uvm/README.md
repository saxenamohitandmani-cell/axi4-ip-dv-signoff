# SystemVerilog UVM study guide

[Portfolio](../../README.md) · [Learning path](../README.md) · [Lab source](labs/README.md) · [Lab archive](UVM_Labs.zip) · [Offline guide](UVM_Study_Guide.html)

Follow an APB request from a sequence to the RTL and back. The 25 chapters include 200 interview questions. Expand each answer after trying it yourself. For search, review tracking and four interactive examples, download the HTML file and open it in a browser.

## Try a debugging exercise

Compare the [normal](labs/evidence/02_wait_normal.csv) and [faulty](labs/evidence/02_wait_fault.csv) APB samples at 45, 55 and 65 ns. Predict whether a readback comparison would catch the change. Then check the [monitor](labs/agent.svh) and [worked solution](labs/solutions.md). No simulator is needed for this exercise.

**Predict the failure first.** A driver puts 0x12 and then 0x34 on a bus. Both waveforms look correct. Your scoreboard prints 0x34 for both writes. Where would you look first? Check whether the monitor published the same object twice. A queue of class handles can point to one object whose contents keep changing. Lab 3 reproduces this exact kind of error.

This guide follows a transaction from a SystemVerilog sequence through an APB driver into RTL, then back through a monitor, scoreboard and register model. Each chapter pairs a concept with an implementation decision and eight interview questions. The examples assume basic familiarity with clocks, registers and SystemVerilog syntax. Expand a question in the offline edition after answering it aloud.

## Fourteen days of practice

Use a one-hour session. Spend 10 minutes predicting behavior, 20 studying a chapter pair, 20 coding or tracing and 10 explaining your answer without notes. Repeat a missed question the next day. For a short interview sprint prioritize days 1, 3, 5, 7, 9, 11 and 14.

| Day | Chapters | What to produce without copying |
| --- | --- | --- |
| 1 | 01–02 | Draw the bench and reproduce a handle-aliasing bug. |
| 2 | 03–04 | Order the phases and run the factory override in Lab 1. |
| 3 | 05–06 | Route two virtual interfaces and mark the sampling edge. |
| 4 | 07–08 | Write a legal transaction and trace one sequence call. |
| 5 | 09–10 | Code a driver, then diagnose a hung item handshake. |
| 6 | 11–12 | Build an active/passive agent and expose Lab 3’s sharing bug. |
| 7 | 13–14 | Write a FIFO reference model and explain its coverage holes. |
| 8 | 15 | Coordinate two agents and handle a timeout cleanly. |
| 9 | 16–17 | Build a register map, adapter and prediction strategy. |
| 10 | 18 | Trace APB setup and access. Run Labs 2 and 6. |
| 11 | 19 | Reassemble AXI channels and handle out-of-order completions. |
| 12 | 20–21 | Triage a log and define the reset and end-of-test contract. |
| 13 | 22–24 | Run all seven exercises and audit evidence against the plan. |
| 14 | 25 | Complete a timed mock interview and a bridge design exercise. |

**Scope and sources.** [IEEE 1800.2-2020](https://standards.ieee.org/ieee/1800.2/7567/) defines UVM. [IEEE 1800-2023](https://standards.ieee.org/ieee/1800/7743/) defines SystemVerilog. The labs use [Accellera’s 2020.3.2 implementation](https://www.accellera.org/downloads/standards/uvm). Linked class pages document APIs from the 1800.2-2020 family. The [UVM 1.2 User’s Guide](https://accellera.org/images/downloads/standards/uvm/uvm_users_guide_1.2.pdf#page=52) remains useful for architecture. Check release-specific behavior against the library you compile.

**Interview evidence.** Of the 200 questions, 44 cover topics from 22 public accounts and 156 are original exercises. A linked employer label identifies a publicly reported topic, paraphrased from a candidate account. Reports are anecdotal. The unlabelled questions are additional exercises. The answers, concrete numbers, scenarios and suggested designs are teaching material. Public accounts cannot cover every private interview.

## Chapters

| Chapter | Concept | Interview questions |
| --- | --- | --- |
| 01 | [Follow one transaction through the bench](chapters/01-follow-one-transaction-through-the-bench.md) | Q001–Q008 |
| 02 | [Class handles, copying and polymorphism](chapters/02-class-handles-copying-and-polymorphism.md) | Q009–Q016 |
| 03 | [Phases, construction and objections](chapters/03-phases-construction-and-objections.md) | Q017–Q024 |
| 04 | [Factory creation and overrides](chapters/04-factory-creation-and-overrides.md) | Q025–Q032 |
| 05 | [Configure the right instance](chapters/05-configure-the-right-instance.md) | Q033–Q040 |
| 06 | [Virtual interfaces and cycle-accurate sampling](chapters/06-virtual-interfaces-and-cycle-accurate-sampling.md) | Q041–Q048 |
| 07 | [Transactions and constrained random stimulus](chapters/07-transactions-and-constrained-random-stimulus.md) | Q049–Q056 |
| 08 | [Sequence lifecycle and item handshake](chapters/08-sequence-lifecycle-and-item-handshake.md) | Q057–Q064 |
| 09 | [Drivers, pipelining and response ownership](chapters/09-drivers-pipelining-and-response-ownership.md) | Q065–Q072 |
| 10 | [Arbitration, locks and sequence control](chapters/10-arbitration-locks-and-sequence-control.md) | Q073–Q080 |
| 11 | [Agent construction and trustworthy monitors](chapters/11-agent-construction-and-trustworthy-monitors.md) | Q081–Q088 |
| 12 | [TLM ports, exports, implementations and FIFOs](chapters/12-tlm-ports-exports-implementations-and-fifos.md) | Q089–Q096 |
| 13 | [Scoreboards for in-order and out-of-order traffic](chapters/13-scoreboards-for-in-order-and-out-of-order-traffic.md) | Q097–Q104 |
| 14 | [Functional coverage and assertions](chapters/14-functional-coverage-and-assertions.md) | Q105–Q112 |
| 15 | [Virtual sequences and concurrency](chapters/15-virtual-sequences-and-concurrency.md) | Q113–Q120 |
| 16 | [Register abstraction layer from scratch](chapters/16-register-abstraction-layer-from-scratch.md) | Q121–Q128 |
| 17 | [Desired value, mirror, hardware and side effects](chapters/17-desired-value-mirror-hardware-and-side-effects.md) | Q129–Q136 |
| 18 | [Read APB waveforms like a verification engineer](chapters/18-read-apb-waveforms-like-a-verification-engineer.md) | Q137–Q144 |
| 19 | [AXI4 and NoC checking across interfaces](chapters/19-axi4-and-noc-checking-across-interfaces.md) | Q145–Q152 |
| 20 | [Reporting, callbacks and controlled fault injection](chapters/20-reporting-callbacks-and-controlled-fault-injection.md) | Q153–Q160 |
| 21 | [Reset, draining and end-of-test races](chapters/21-reset-draining-and-end-of-test-races.md) | Q161–Q168 |
| 22 | [Debug from the first missing event](chapters/22-debug-from-the-first-missing-event.md) | Q169–Q176 |
| 23 | [Reuse, migration and regression sign-off](chapters/23-reuse-migration-and-regression-sign-off.md) | Q177–Q184 |
| 24 | [Seven reproducible UVM labs](chapters/24-seven-reproducible-uvm-labs.md) | Q185–Q192 |
| 25 | [Mock interview and design challenge](chapters/25-mock-interview-and-design-challenge.md) | Q193–Q200 |

## Reproduce the lab results

The [lab instructions](labs/README.md) cover the simulator setup and the scope of the tests. From the repository root, run the following command with Python 3.9 or later to count the 12 planned cases in the seven normal traces.

```bash
python3 learning/uvm/labs/coverage.py
```

The [saved results](labs/evidence/results.csv) cover seven normal and seven fault-injected runs of the APB teaching peripheral. The AXI4 and NoC chapters are design exercises. The results apply only to the APB lab.
