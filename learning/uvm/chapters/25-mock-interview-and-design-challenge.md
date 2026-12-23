# 25  Mock interview and design challenge

[Previous](24-seven-reproducible-uvm-labs.md) · [Contents](../README.md) · [Labs](../labs/README.md)

Use a 60-minute timer. Give answers aloud, then write the critical code without an editor. A strong answer identifies a contract, shows a trace, predicts a failure and names the evidence that would distinguish two causes. If a question is underspecified, state your assumption before coding.

| Minutes | Assignment | Evidence to show |
| --- | --- | --- |
| 0–8 | Describe a verification environment you know | Ownership, TLM connections, one escaped risk |
| 8–20 | Write a sequence, sequencer connection and driver | Legal handshake, no data loss under stall |
| 20–32 | Design an out-of-order checker | Repeated ID, independent expected data and leftovers |
| 32–42 | Explain register prediction | A read that hides a faulty write |
| 42–52 | Triage a failing trace | First wrong event, root cause and regression check |
| 52–60 | Defend coverage and reuse | A missed requirement and a concrete next test |

For each part award zero for an unsupported answer, one for a plausible design and two for a design you can demonstrate on a counterexample. This is a personal revision rubric. Revisit each topic below two and repeat with changed timing or data.

**Five-minute coding rehearsal.** For a single-port 32-bit RAM, define a request with address, write direction and 32-bit payload. State whether address units are bytes or words and when reads return. Start with the following partial implementation. Add an interface, drive task, agent connection and a response check from chapters 06–11. This example assumes a nonpipelined driver that fills the original item before acknowledgement.

```systemverilog
typedef uvm_sequencer #(ram_item) ram_sqr;

task ram_seq::body();
  ram_item t;
  for (int i=0; i<2; i++) begin
    t = ram_item::type_id::create("t");
    start_item(t);
    t.addr = 'h10;
    t.wr = (i == 0);
    t.data = 32'hcafef00d;
    finish_item(t);
    if (!t.wr && t.rdata !== 32'hcafef00d)
      `uvm_error("RAM", "Readback mismatch")
  end
endtask

task ram_driver::run_phase(uvm_phase phase);
  ram_item t;
  forever begin
    seq_item_port.get_next_item(t);
    drive_and_sample(t);
    seq_item_port.item_done();
  end
endtask
```

**Capstone exercise.** Design a checker for an AXI4-Lite to APB bridge. Use 32-bit data, single-beat accesses, an aligned address range, full strobes in the base scenario and one outstanding write plus one read at most. Permit W before AW. No reset occurs mid-access in the first version. State the bridge’s arbitration policy before checking order. The extension adds partial strobes, contention and reset. Consult [Arm AXI](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf?hash=6325311012DDADF238C35A6C0FD734E520754F82&la=en&revision=71bd7c57-2ed7-487b-bc3e-68c4ab56fa5f#page=41) and [Arm APB](https://documentation-service.arm.com/static/60d5b505677cf7536a55c245#page=32) for protocol rules. Error translation and reset behavior need a bridge specification.

```mermaid
flowchart TD
 A["Accepted AW"] --> C["Pair by write order"]
 B["Accepted W"] --> C
 C --> D["Predict APB write"]
 E["Accepted AR"] --> F["Predict APB read"]
 D --> G["Apply bridge arbitration"]
 F --> G
 G --> H["Compare APB completion"]
 H -->|write| I["Check B response"]
 H -->|read| J["Check R data and status"]
```

**Worked trace.** W is accepted on edge 1 with 0x55. AW is accepted on edge 3 at CTRL. Under a registered bridge policy, APB setup is edge 4, access waits at edge 5 and completes at edge 6. BVALID is first sampled high at edge 7 with OKAY and remains high through BREADY at edge 9. The scoreboard records one pair, one APB write and one B handshake. Replaying the APB write on every stalled B cycle duplicates a side effect. A final read of CTRL can miss this. Repeat using a FIFO push and inspect COUNT.

## Interview practice

**Q193 · Code a sequence, sequencer and driver for a 32-bit RAM under time pressure.**  [Reported at Meta](https://www.jointaro.com/interviews/companies/meta/experiences/design-verification-santa-clara-ca-april-1-2025-no-offer-neutral-82095640/)

<details>
<summary>Show answer</summary>

Declare a typed item and typed sequencer. Create each item, start and finish it, connect the pull port and drive only legal edges. Capture the read at the specified latency before item_done or return a correctly identified response. Check an independent expected word.

</details>

**Q194 · How would you structure an asynchronous FIFO verification environment?**  [Reported at Amazon](https://www.jointaro.com/interviews/companies/amazon/experiences/design-verification-engineer-united-states-may-1-2025-no-offer-positive-1a9c17fd/)

<details>
<summary>Show answer</summary>

Use separate write and read interfaces, clock-aware agents and independent monitors. Predict order from accepted operations, model domain-specific flags with the specified synchronization delay, vary clock relationships and check reset release. Combine simulation with CDC analysis.

</details>

**Q195 · How do you size a FIFO for a burst when service is slower than arrivals?**  [Reported at NVIDIA](https://www.jointaro.com/interviews/companies/nvidia/experiences/verification-internship-santa-clara-ca-february-1-2020-no-offer-positive-93fee997/)

<details>
<summary>Show answer</summary>

Compute the peak cumulative accepted arrivals minus departures with initial occupancy and actual phase offsets. For an empty FIFO receiving eight words with departures only after arrivals 3 and 6, the peak is six. Add headroom for control latency if required. Sustained overload needs throttling.

</details>

**Q196 · W arrives before AW. Should the monitor reject it?**

<details>
<summary>Show answer</summary>

No. Collect each accepted channel independently. Pair in order when both exist and enforce the bridge’s outstanding limit. Check response generation only after the required handshakes and implementation conditions.

</details>

**Q197 · Why can a write-to-CTRL test miss duplicate writes?**

<details>
<summary>Show answer</summary>

Two identical writes can produce the same final value. Count accepted transactions or use a side-effecting target such as a FIFO. Also compare upstream handshakes to downstream completions.

</details>

**Q198 · How do you decide whether a slow response is a bug?**

<details>
<summary>Show answer</summary>

Check for a specified bound and distinguish internal latency from sink backpressure. Without a bound use a diagnostic watchdog, capture the oldest pending operation and avoid presenting a chosen timeout as a protocol violation.

</details>

**Q199 · What changes when partial strobes are introduced?**

<details>
<summary>Show answer</summary>

Track the byte mask in both predicted and observed operations. Verify the specified downstream strobe, rejection or read-modify-write policy. A read-modify-write can be unsafe on side-effecting registers.

</details>

**Q200 · What would you show in a five-year DV interview to demonstrate ownership?**

<details>
<summary>Show answer</summary>

Present a requirement you translated, a design choice you defended, an actual failure trace, the fix and evidence it remained fixed. Give measured numbers with their denominators. Clearly identify your own contribution and any remaining limits.

</details>


## Continue beyond the guide

Read one real environment with the same questions you used here. Trace a configuration field, a sequence start, a monitor publication and the corresponding check. Start with the [OpenTitan UART verification plan](https://opentitan.org/book/hw/ip/uart/dv/index.html) or [SPI device verification](https://opentitan.org/book/hw/ip/spi_device/dv/index.html). Compare the published test plan with the checks you can identify. Then change one requirement in your own lab, make the test fail for the right reason and rerun the previous cases after the change.

---

[Previous](24-seven-reproducible-uvm-labs.md) · [Contents](../README.md) · [Labs](../labs/README.md)
