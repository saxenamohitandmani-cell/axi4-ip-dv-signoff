# 18  Read APB waveforms like a verification engineer

[Previous](17-desired-value-mirror-hardware-and-side-effects.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](19-axi4-and-noc-checking-across-interfaces.md)

An APB transfer has one setup cycle followed by one or more access cycles. Complete only when select, enable and ready are all high at a rising edge. A wait extends access and preserves the required controls. A later transfer needs another setup even when the same peripheral stays selected. Read [Arm’s APB specification](https://documentation-service.arm.com/static/60d5b505677cf7536a55c245#page=32) for the signal and operating-state rules.

```mermaid
flowchart LR
 A["Idle"] --> B["Setup"]
 B --> C["Access"]
 C -->|ready low| C
 C -->|ready high| D["Complete"]
 D -->|next transfer| B
 D -->|no work| A
```

Complete above denotes the accepting edge. It adds no extra APB phase. In this lab the driver deliberately inserts an idle cycle between transfers.

## Find the first broken edge

In Lab 2 the setup carries 0x5A. Access stalls for one cycle. The faulty driver changes the data to 0x5B before the acceptance edge. The completed write stores 0x5B. The subsequent read also returns 0x5B. A data model that accepts observed writes can agree perfectly. A setup-to-access stability check catches the original issue.

| Time | sel | enable | ready | Normal or faulty write data |
| --- | --- | --- | --- | --- |
| 45 ns | 1 | 0 | 0 | Both carry 0x5A in setup |
| 55 ns | 1 | 1 | 0 | Both hold 0x5A during wait |
| 65 ns | 1 | 1 | 1 | Normal 0x5A, faulty 0x5B |

**The peripheral contract.** The lab accepts 32-bit whole-word transfers and implements a small set of byte offsets. Its errors have no state effect. This policy is part of the example IP. APB leaves error side effects peripheral-specific.

| Offset | Read | Write |
| --- | --- | --- |
| 0x00 CTRL | Stored low byte, upper bits zero | Replace low byte |
| 0x04 FIFO | Pop oldest byte, error if empty | Push byte, error if two entries already stored |
| 0x08 COUNT | Occupancy | Error, read-only |
| 0x0C FLAGS | Sticky bits, reset 0x0F | Clear bits whose write value is one |
| Other | Error | Error |

**Debug task.** At address 0x04, push 0x2A then 0x6B. The next push is rejected. Read count and expect two. On the next FIFO read require 0x2A. In the faulty design at 225 ns, the output selects the second slot and returns 0x6B. A count-only checker sees nothing wrong.

## Interview practice

**Q137 · How do you drive back-to-back transactions from a sequence?**  [Reported at Dolphin Technology](https://www.glassdoor.com/Interview/Q-Can-you-explain-the-difference-between-blocking-and-non-blocking-assignments-in-SystemVerilog-Q-How-would-you-verify-a-QTN_8278695.htm)

<details>
<summary>Show answer</summary>

Queue independent requests with no unnecessary stimulus delay and design the driver to achieve the required throughput. On APB the next cycle after completion must be setup. PSEL may remain high for the same target.

</details>

**Q138 · Can APB support multiple simultaneously outstanding pin transactions?**

<details>
<summary>Show answer</summary>

APB serializes its setup and access phases. A bridge or driver may buffer several upstream requests and execute one APB transfer at a time. Keep upstream acceptance separate from downstream completion.

</details>

**Q139 · Why is waiting for a rising edge of PREADY insufficient?**

<details>
<summary>Show answer</summary>

Ready can already be high, and outside access it need not indicate completion. Test the level with PSEL and PENABLE at the sampling edge.

</details>

**Q140 · What must remain stable during waits?**

<details>
<summary>Show answer</summary>

Hold the selected address and direction, applicable controls, and write data and strobes for a write. Check read response at completion under the peripheral’s specified data timing.

</details>

**Q141 · Why can PENABLE be high while this instance’s PSEL is low?**

<details>
<summary>Show answer</summary>

The shared bus can be accessing another peripheral. Gate local checks with the correct selection signal and understand shared controls.

</details>

**Q142 · How would you detect duplicate writes caused by wait states?**

<details>
<summary>Show answer</summary>

Use a side-effecting address such as a FIFO push. Count one commit per completed write and compare occupancy. Rewriting an ordinary RW register can hide the duplicate.

</details>

**Q143 · How do you check a rejected FIFO write?**

<details>
<summary>Show answer</summary>

Predict the full condition before the access. Check the error status and verify that count and subsequent drain order remain unchanged.

</details>

**Q144 · Why is a monitor independent of the driver still insufficient by itself?**

<details>
<summary>Show answer</summary>

A monitor reconstructs what happened. A separate intent check determines whether the correct transaction was generated, and a protocol checker verifies stability throughout the transfer.

</details>

---

[Previous](17-desired-value-mirror-hardware-and-side-effects.md) · [Contents](../README.md) · [Labs](../labs/README.md) · [Next](19-axi4-and-noc-checking-across-interfaces.md)
