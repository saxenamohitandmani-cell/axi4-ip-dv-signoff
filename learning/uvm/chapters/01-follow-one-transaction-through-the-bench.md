# 01  Follow one transaction through the bench

[Contents](../README.md) · [Labs](../labs/README.md) · [Next](02-class-handles-copying-and-polymorphism.md)

The Universal Verification Methodology (UVM) is a SystemVerilog class library and a set of conventions for building reusable verification environments. Start with three questions. Who chooses the operation? Who acts at the pins? What independent observation would prove that the operation worked?

**Worked requirement.** A write to byte address 0 stores the low eight bits. On the next successful read the upper 24 bits must be zero. Generate a write of 0xA5 followed by a read. If the driver mistakenly writes 0xA4, a checker driven only by observed writes might accept an eventual read of 0xA4. Check both the requested operation against the observed bus and the observed write against the later read.

```mermaid
flowchart TD
  A["Test chooses scenario"] --> B["Sequence builds item"]
  B --> C["Sequencer arbitrates"]
  C --> D["Driver drives interface"]
  D --> E["RTL peripheral"]
  E --> F["Monitor samples pins"]
  F --> G["Reference model and scoreboard"]
  F --> H["Functional coverage"]
  B -.->|intent| I["Request reconciliation"]
  F --> I
```

**Separate the hierarchy from data flow.** The HDL top instantiates the clock, interface and design under test (DUT). The UVM root manages the component tree. A test creates an environment. An environment assembles agents, checkers and reference models. An active agent normally contains a driver, sequencer and monitor. A sequence is an object that executes on a sequencer. It is outside the component tree.

| Role | Owns | Common mistake |
| --- | --- | --- |
| Test | Configuration, scenario, completion | Embeds pin-level behavior |
| Sequence | Transaction intent and ordering | Assumes every request completed |
| Sequencer | Arbitration and request routing | Gets treated as a signal driver |
| Driver | Protocol timing and returned status | Acknowledges before saving data |
| Monitor | Independent reconstruction | Publishes once for every wait edge |
| Scoreboard | Prediction, matching, final accounting | Accepts an empty test |
| Subscriber | Observation and measurement | Mutates a shared transaction |

Read [OpenTitan’s testbench architecture](https://opentitan.org/book/hw/dv/sv/cip_lib/index.html) and [verification methodology](https://opentitan.org/book/doc/contributing/dv/methodology/index.html). Locate the boundaries between reusable infrastructure and IP-specific prediction.

## Interview practice

**Q001 · Draw a reusable UVM testbench. What connects to what?**  [Reported at Rambus](https://www.glassdoor.com/Interview/fork-join-use-in-a-sequence-UVM-Test-bench-architecture-Virtual-interface-requirement-etc-QTN_5076324.htm)

<details>
<summary>Show answer</summary>

Draw the HDL interface beside the DUT, the driver and monitor holding virtual handles, a pull connection from driver to sequencer and analysis connections from monitor to checking and coverage. Identify which test creates each component.

</details>

**Q002 · How does a sequence item reach the DUT?**  [Reported at NVIDIA](https://www.jointaro.com/interviews/companies/nvidia/experiences/verification-internship-santa-clara-ca-february-1-2020-no-offer-positive-93fee997/)

<details>
<summary>Show answer</summary>

A sequence requests a grant and submits an object. The driver retrieves it through the sequencer connection, converts its fields into signal values and observes the bus completion rule. The RTL sees signals.

</details>

**Q003 · How is the UVM class hierarchy organized?**  [Reported at Google](https://www.jointaro.com/interviews/companies/google/experiences/design-verification-engineer-bengaluru-july-1-2025-no-offer-positive-b0f3046a/)

<details>
<summary>Show answer</summary>

The common base uvm_object supports data operations. Components derive through uvm_report_object, form a persistent tree and participate in phasing. Sequence items derive through uvm_transaction. Sequences are specialized sequence items.

</details>

**Q004 · How would you explain a bench you have worked on?**  [Reported at Apple](https://www.glassdoor.com/Interview/1-Few-questions-on-writing-constraints-for-certain-scenarios-2-FSM-for-number-divisible-by-3-3-UVM-subscriber-sequen-QTN_1966595.htm)

<details>
<summary>Show answer</summary>

Start with one requirement. Identify the agents and their roles, show the request and observation paths, explain one reference-model decision and close with an actual failure and regression result.

</details>

**Q005 · Is a passing UVM test a correctness proof?**

<details>
<summary>Show answer</summary>

It means the enabled checks found no failures in that run. Other seeds, legal traffic and unchecked behavior remain possible. Review stimulus, assertions, coverage and checker sensitivity.

</details>

**Q006 · What should a passive agent retain?**

<details>
<summary>Show answer</summary>

Keep its monitor, relevant configuration and observations. Disable stimulus generation and pin driving. A checker or coverage subscriber may remain in the environment.

</details>

**Q007 · What is the difference between a test and a sequence?**

<details>
<summary>Show answer</summary>

A test is a component that configures and coordinates an environment. A sequence is a transient object implementing a stimulus scenario that different tests can reuse.

</details>

**Q008 · How can a scoreboard miss a faulty driver?**

<details>
<summary>Show answer</summary>

If it predicts solely from observed writes it can agree with an incorrectly driven value. Independently reconcile intent, accepted address, data, masks and response status.

</details>

---

[Contents](../README.md) · [Labs](../labs/README.md) · [Next](02-class-handles-copying-and-polymorphism.md)
