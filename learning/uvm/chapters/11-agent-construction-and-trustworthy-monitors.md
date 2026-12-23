# 11  Agent construction and trustworthy monitors

[Previous](10-arbitration-locks-and-sequence-control.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](12-tlm-ports-exports-implementations-and-fifos.md)

Place common pin timing and protocol interpretation in the agent. In active mode create a sequencer, driver and monitor. In passive mode instantiate only the observation logic and any independent checks. A virtual interface is still required for the monitor. Keep the same analysis contract for both modes.

```systemverilog
mon = apb_monitor::type_id::create("mon",this);
if (get_is_active()==UVM_ACTIVE) begin
  sqr=uvm_sequencer#(apb_item)::type_id::create("sqr",this);
  drv=apb_driver::type_id::create("drv",this);
end
// In connect_phase
if (get_is_active()==UVM_ACTIVE)
  drv.seq_item_port.connect(sqr.seq_item_export);
```

**Monitor algorithm.** At setup, capture direction, address and meaningful write data. While in access, compare them to the captured values. On each wait increment a counter. At the accepting edge create a fresh item, sample response and status and call ap.write exactly once. On reset discard any partial transfer according to the reset contract. A monitor must never rely on the driver’s request object to reconstruct an observed transaction.

## What happens when a monitor reuses one object?

At 65 ns in Lab 3 the monitor publishes a write of 0x12. At 105 ns it publishes 0x34. At 145 ns it publishes a read with the write-data bus set to zero. With one reused handle the three history entries all describe that last read. The scoreboard’s immediate calculations were correct, yet its saved history is wrong.

Protect delayed consumers by publishing a new object or a correct clone for each publication. Subscribers must treat the broadcast as read-only. If a consumer needs its own mutable version, clone it before modification. See [analysis port semantics](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/tlm1/uvm_analysis_port-svh.html) and [the component lifecycle](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_component-svh.html).

## Interview practice

**Q081 · What does a passive APB agent drive during reset?**

<details>
<summary>Show answer</summary>

Nothing on the monitored protocol. Its monitor observes reset and clears partial transaction state according to the contract. A separate reset agent can own the reset signal.

</details>

**Q082 · Can a monitor call the driver to learn what transaction was sent?**

<details>
<summary>Show answer</summary>

That couples expected and observed behavior and can hide encoding errors. Sample the pins independently and use a separate path for reconciling intent.

</details>

**Q083 · When should a monitor publish a transaction?**

<details>
<summary>Show answer</summary>

At the observation event defined by its contract. For this APB monitor that is the completed access. Other monitors may publish distinct request and response events.

</details>

**Q084 · Why can history show repeated data even though every write log was unique?**

<details>
<summary>Show answer</summary>

The logger printed values immediately. A later consumer dereferenced handles after the publisher reused the same object. Compare identities and timestamps.

</details>

**Q085 · Where is the cheapest safe place to clone?**

<details>
<summary>Show answer</summary>

An immutable fresh publication can serve all readers. Clone only at boundaries needing mutation or retention against an unsafe producer. Benchmark before introducing object pooling.

</details>

**Q086 · Can a monitor enforce protocol rules and publish data?**

<details>
<summary>Show answer</summary>

Yes. Keep immediate protocol checks and transaction creation separate enough that malformed cycles are reported and never silently converted into ordinary transfers.

</details>

**Q087 · How do you guard against unknowns on a four-state simulator?**

<details>
<summary>Show answer</summary>

Check sampled controls with $isunknown and use explicit four-state comparisons for required data. Check valid bytes before converting them to two-state storage.

</details>

**Q088 · How do you test a monitor independently?**

<details>
<summary>Show answer</summary>

Drive scripted pin traces with known expected events. Include waits, back-to-back setup, reset and malformed access. Check count, timestamp, contents and handle ownership.

</details>

---

[Previous](10-arbitration-locks-and-sequence-control.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](12-tlm-ports-exports-implementations-and-fifos.md)
