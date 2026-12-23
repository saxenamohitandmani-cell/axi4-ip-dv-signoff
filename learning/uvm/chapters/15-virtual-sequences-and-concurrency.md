# 15  Virtual sequences and concurrency

[Previous](14-functional-coverage-and-assertions.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](16-register-abstraction-layer-from-scratch.md)

A virtual sequence coordinates work on multiple sequencers. A virtual sequencer is an optional component that holds typed handles to those sequencers. You can also inject the handles directly into the coordinating sequence. Choose a single owner for shared resources and make dependencies explicit.

```mermaid
flowchart TD
 A["Test raises objection"] --> B["Configure bridge"]
 B --> C["Start traffic sequence"]
 B --> D["Start backpressure sequence"]
 C --> E["Join producers"]
 D --> E
 E --> F["Wait for retirement or timeout"]
 F --> G["Drop objection"]
```

```systemverilog
class system_seq extends uvm_sequence #(uvm_sequence_item);
  `uvm_object_utils(system_seq)
  uvm_sequencer #(apb_item) a, b;
  function new(string name="system_seq"); super.new(name); endfunction
  task body();
    bus_sequence left, right;
    left=bus_sequence::type_id::create("left");
    right=bus_sequence::type_id::create("right");
    left.lab=2; right.lab=3;
    fork
      left.start(a,this);
      right.start(b,this);
    join
  endtask
endclass
```

This extension requires two initialized, independent agents. Assign a and b before calling `vseq.start(null)`. The coordinating sequence must never send an item through a null sequencer. The lab uses only one physical agent.

**Timeout design.** A join_any lets the parent continue after the first child finishes. The other child keeps running. Put the race inside an isolated child process before using disable fork. Canceling the process that called start may leave outstanding sequencer or driver state. Use a clean abort policy for accepted work or terminate a failed simulation with diagnostic context.

**Event race.** A bare event notification can occur before a waiter starts. For persistent conditions store state and test it. Use a mailbox or FIFO when every notification must be retained. `uvm_event::wait_ptrigger` can detect an earlier trigger in the same time slice. It is not a history queue.

Read [sequence control](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/seq/uvm_sequence_base-svh.html), [events](https://uvmkit.com/1800.2-2020-1.1/docs/extended_html/files/base/uvm_event-svh.html) and [multi-agent integration](https://opentitan.org/book/hw/ip/spi_device/dv/index.html).

**Choose the synchronization primitive.** Use a semaphore to limit concurrent owners, a mailbox or TLM FIFO for durable data delivery and a uvm_barrier for a rendezvous where a known number of participants must arrive. A barrier can wait forever if a passive agent never participates. The `uvm_declare_p_sequencer` macro declares a typed handle and introduces a runtime cast. If a test starts that sequence on an incompatible sequencer, expect a cast failure. Passing the two leaf handles explicitly avoids that coupling.

## Interview practice

**Q113 · When would you use fork and join in a sequence?**  [Reported at Rambus](https://www.glassdoor.com/Interview/fork-join-use-in-a-sequence-UVM-Test-bench-architecture-Virtual-interface-requirement-etc-QTN_5076324.htm)

<details>
<summary>Show answer</summary>

To launch independent sequences on different agents, overlap injection with backpressure or coordinate channels. Give each child its own object and define what completion means before joining.

</details>

**Q114 · Do you need a virtual sequencer for a virtual sequence?**

<details>
<summary>Show answer</summary>

No. Pass typed sequencer handles directly or through a context object. A virtual sequencer centralizes those handles when many scenarios share them.

</details>

**Q115 · How do m_sequencer and p_sequencer differ?**

<details>
<summary>Show answer</summary>

m_sequencer is the generic sequencer handle. The declare_p_sequencer macro adds a typed handle with a checked cast. It increases coupling to that sequencer type.

</details>

**Q116 · Can vseq.start(null) be valid?**

<details>
<summary>Show answer</summary>

Yes for a coordinator that starts children on explicit sequencers and uses no local sequencer-dependent functions. Check typed sequencer expectations first.

</details>

**Q117 · Why do all forked threads sometimes use the final loop index?**

<details>
<summary>Show answer</summary>

They share the loop variable and may begin after it changes. Capture an automatic copy for each iteration before spawning work.

</details>

**Q118 · How do join, join_any and join_none differ?**

<details>
<summary>Show answer</summary>

join waits for all children. join_any waits for one. join_none immediately lets the parent continue. Newly spawned children begin once the parent process suspends or terminates.

</details>

**Q119 · How can a timeout corrupt the next test operation?**

<details>
<summary>Show answer</summary>

An orphaned worker may keep driving pins, own a lock or return a late response. Quiesce the driver, reconcile outstanding work and stop any remaining workers through a defined policy.

</details>

**Q120 · How would you coordinate initialization and traffic?**

<details>
<summary>Show answer</summary>

Finish reset, complete configuration writes, verify key readbacks, then release dependent traffic. Replace arbitrary sleeps with observable completion conditions and watchdogs.

</details>

---

[Previous](14-functional-coverage-and-assertions.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](16-register-abstraction-layer-from-scratch.md)
