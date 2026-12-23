# 21  Reset, draining and end-of-test races

[Previous](20-reporting-callbacks-and-controlled-fault-injection.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](22-debug-from-the-first-missing-event.md)

The last sequence item, last bus request, last response and last comparison can occur at four different times. Define a test’s completion condition in terms of the work that matters. One robust approach is to stop new stimulus, confirm all accepted operations have retired or been legally canceled, and check that no monitor or scoreboard work remains.

```mermaid
flowchart TD
 A["Stop new requests"] --> B["Snapshot accepted counts"]
 B --> C{"Work remains?"}
 C -->|Yes| D{"Deadline reached?"}
 D -->|No| E["Wait for progress or clock"]
 E --> C
 D -->|Yes| F["Dump outstanding keys and fail"]
 C -->|No| G["Check final invariants"]
 G --> H["Drop final objection"]
```

**Accounting invariant.** For a one-response-per-request protocol, accepted = completed + canceled + outstanding. Count a transaction once. Track beats separately. A scoreboard queue may be empty while a worker is processing a popped item. Include that in-flight work and require a meaningful minimum activity check. An expected count of zero is legitimate only for a deliberate idle test.

**Mid-test reset design.** Stop issuing new work. Decide whether current operations finish, replay or cancel. Put the interface in its specified reset state, handle any item the driver owns and reconcile every response. Clear partial monitor state. Reset the expected model, relevant queues and RAL state according to retention. Resume only after reset release and required initialization.

An epoch counter separates traffic on either side of reset when hardware or an observation rule gives a sound way to associate late responses. Blindly assigning a late response the current epoch can pair stale data with a new request. If tags may be reused, enforce a drain, quarantine or explicit generation mechanism.

**Lifecycle tools.** Drain time offers a grace period. A project may use phase_ready_to_end to raise a temporary objection while a bounded task finishes, guarding against repeated callbacks. Prefer a clear completion condition with a watchdog. The seven labs model an initial reset only. Mid-test reset is an extension.

See [objections](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_objection-svh.html) and [phase synchronization](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_phase-svh.html).

## Interview practice

**Q161 · Why can the last packet vanish at end of test?**

<details>
<summary>Show answer</summary>

The last objection may drop before the monitor publishes or before an analysis FIFO consumer compares. Trace the four completion timestamps and wait for the last required event.

</details>

**Q162 · Why is drain time alone fragile?**

<details>
<summary>Show answer</summary>

The needed delay can grow with backpressure or configuration. A fixed delay can waste time or miss outstanding work. Track explicit completion and retain a deadline.

</details>

**Q163 · How could phase_ready_to_end cause a new hang?**

<details>
<summary>Show answer</summary>

A callback can repeatedly raise an objection without a bounded release. Guard its state, launch a controlled wait and drop exactly once.

</details>

**Q164 · Does stop_sequences reset the DUT interface?**

<details>
<summary>Show answer</summary>

No. It affects sequencer activity and queues. Coordinate the driver’s currently held request, pin state and any future responses to avoid invalid completion calls.

</details>

**Q165 · What if reset arrives between get_next_item and item_done?**

<details>
<summary>Show answer</summary>

Define a single abort owner. Either complete the held request with a documented abort or coordinate a sequencer flush that prevents a second stale acknowledgement.

</details>

**Q166 · When is flushing a scoreboard incorrect?**

<details>
<summary>Show answer</summary>

When hardware must retain or return pre-reset work. Preserve the specified subset and prove canceled work cannot return as a new transaction.

</details>

**Q167 · How do you detect an idle false pass?**

<details>
<summary>Show answer</summary>

Require planned activity and accepted-operation counts. Cross-check requests, monitor publications and comparisons. Report unexpectedly empty tests.

</details>

**Q168 · Can a forever monitor keep the simulation alive by itself?**

<details>
<summary>Show answer</summary>

A blocking loop without objections does not by itself hold the phase. A zero-delay loop can prevent time advancing, which is a different failure mode.

</details>

---

[Previous](20-reporting-callbacks-and-controlled-fault-injection.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](22-debug-from-the-first-missing-event.md)
