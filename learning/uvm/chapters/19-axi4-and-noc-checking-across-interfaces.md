# 19  AXI4 and NoC checking across interfaces

[Previous](18-read-apb-waveforms-like-a-verification-engineer.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](20-reporting-callbacks-and-controlled-fault-injection.md)

Each AXI channel has its own VALID/READY handshake. Record a beat once per rising edge with both signals high. Preserve payload and VALID across stalls. AW and W can arrive in either order. AXI4 has no WID. Reading them in one blocking thread with a mandatory AW-first assumption can miss legal traffic.

```mermaid
flowchart TD
 A["AW address stream"] --> C["Pair in write order"]
 B["W data stream"] --> C
 C --> D["Check beat count and WLAST"]
 D --> E["Eligible responses by ID"]
 F["Accepted B channel"] --> G["Retire matching write"]
 E --> G
 H["Accepted AR stream"] --> I["Pending reads by ID"]
 I --> J["Check R beats and RLAST"]
```

**Write reconstruction.** Store accepted AW records in order. Assemble accepted W beats into bursts. Join the oldest applicable records using the interface’s ordering rules. Validate LEN+1 beats with widened arithmetic and exactly one final WLAST. A write response must be eligible when BVALID is asserted, even if BREADY is low. Only retire on the B handshake. A separate deadline or outstanding check catches missing last beats and responses.

**Read reconstruction.** Each accepted AR appends a record to a queue indexed by source and ARID. On offered RVALID check that a request is eligible, compare RID, expected data, status and RLAST against the head. Consume only on RREADY as well. A stalled last beat remains pending. Independent read and write streams must follow their applicable ordering rules. An equal numeric ARID and AWID alone does not impose a global total order.

**NoC extension.** At the network interface, capture source, destination, ID, QoS and a local ordinal. Track ingress, header fields and egress separately. A local ID can repeat across clients and within a single client. To check arbitration, compare the winner only against eligible requests at the decision point. Include credit, output lock, virtual channel and QoS class in that sample.

**Packing exercise.** Suppose a 12-bit ID occupies [59:48] and a four-bit QoS field is added at [55:52]. Both write ID bits 7 through 4. Writing QoS=2 last converts ID=0xABC to 0xA2C. Vary both fields independently, check bit positions and reconcile the decoded header. A testbench that derives QoS from the overlapping ID bits can conceal the defect.

See [Arm IHI 0022H, A3 through A6](https://developer.arm.com/-/media/Arm%20Developer%20Community/PDF/IHI0022H_amba_axi_protocol_spec.pdf?hash=6325311012DDADF238C35A6C0FD734E520754F82&la=en&revision=71bd7c57-2ed7-487b-bc3e-68c4ab56fa5f#page=41) for AXI4 channel dependencies and ordering. The NoC layout and arbitration policy are design exercises.

## Interview practice

**Q145 · How can you monitor five channels without missing simultaneous handshakes?**

<details>
<summary>Show answer</summary>

Sample them in one clocked collector or use separate channel monitors with timestamps. Merge events with deterministic same-edge rules. Never block sampling of W while waiting for AW.

</details>

**Q146 · Which identifier should the scoreboard use?**

<details>
<summary>Show answer</summary>

Use the protocol’s ordering key, plus source and direction when required. Keep an ordered queue for repeated IDs. UVM routing IDs serve a different purpose.

</details>

**Q147 · Why check BVALID before the B handshake?**

<details>
<summary>Show answer</summary>

A premature response is already a protocol error when offered. A stalled responder could otherwise become eligible later and escape a completion-only checker.

</details>

**Q148 · How many beats are represented by LEN=255?**

<details>
<summary>Show answer</summary>

256 for a supported AXI4 INCR burst. Extend LEN before adding one. Check burst-type restrictions and the 4 KiB boundary separately.

</details>

**Q149 · How do you verify strobes on a narrow write?**

<details>
<summary>Show answer</summary>

Calculate valid lanes from address, size, beat and bus width. Apply only legal asserted strobes in the byte-addressed memory model. Check unselected bytes remain unchanged.

</details>

**Q150 · How do you distinguish network duplication from legitimate ID reuse?**

<details>
<summary>Show answer</summary>

Assign occurrence numbers in the allowed ordering domain. Reconcile one accepted ingress packet with one matching egress packet and preserve per-flow multiplicity.

</details>

**Q151 · How do you test QoS without imposing a policy the protocol never specified?**

<details>
<summary>Show answer</summary>

Obtain the IP arbitration contract. Generate contention across classes, ties and credit stalls. Check the promised policy and timing under the eligible set at each decision.

</details>

**Q152 · Can a latency histogram prove absence of starvation?**

<details>
<summary>Show answer</summary>

No. Report the measured distribution and unretired operations, including censored requests. For a guaranteed bound use a justified service model and a separate temporal check or proof.

</details>

---

[Previous](18-read-apb-waveforms-like-a-verification-engineer.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](20-reporting-callbacks-and-controlled-fault-injection.md)
