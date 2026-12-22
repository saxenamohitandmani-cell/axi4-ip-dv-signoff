# 02 · AXI4-Stream packet multiplexer

[Learning path](../../learning/README.md) · [RTL](rtl/axis_packet_mux.sv) · [SystemVerilog scoreboard](tb/tb_axis_packet_mux.sv)

Four producers share a 32-bit output. Once a packet starts, its beats must stay together, even if its source pauses or the receiver stalls. The implementation carries TDATA, TKEEP, TLAST and a generated two-bit output TID identifying the source. Lane 0 uses the least significant slices. TUSER, TDEST and input IDs are outside this interface.

```mermaid
flowchart LR
  A[Four input lanes] --> B[Two slots per lane]
  B --> C[Round-robin selector]
  D[Packet owner] --> C
  C --> E[Output register]
  E --> F[Receiver]
  F -->|READY| E
  C -->|Nonfinal beat| D
```

## Read the design in this order

- **Storage** — Each lane stores two 37-bit words. One word contains 32 data bits, four byte qualifiers and one end flag. Count 0 accepts into the head. Count 1 can accept and remove in the same cycle. Count 2 deasserts READY until space is visible. This costs a refill cycle on a full lane and breaks the combinational path from receiver READY to sender READY.
- **Selection** — Beginning at `cursor`, inspect lanes in circular order. At a packet boundary choose the first nonempty one. While locked, wait for the owner, including cycles when it has no data. A missing TLAST can therefore block other lanes. Fairness assumes eventual packet completion and downstream progress.
- **Output** — `load` allows replacement only when the register is empty or the receiver is ready. Advance priority when TLAST enters this register. A stalled final beat cannot be overwritten because `load` stays low.

With all lanes sending single-beat packets and the receiver ready, cycles 3, 4 and 5 of the test respectively accept inputs, load lane 0 and retire lane 0. The next transfer is lane 1. Draw these three edges before viewing the trace.

## Verification plan

```bash
make axis_packet_mux SEEDS=7 WAVES=1
gtkwave sim_out/portfolio/axis_packet_mux/axis_packet_mux.vcd
```

| ID | Scenario | Failure detector |
|---|---|---|
| M1 | Saturated inputs, one-beat packets | Require 0, 1, 2, 3 rotation and no bubbles in cycles 5–69 |
| M2 | Random packet lengths 1–8, source gaps, partial final words | Four reference queues and an independent owner track every field |
| M3 | Random stalls and forced receiver pause | SVA checks stable output and at most one dequeue per edge |
| M4 | Reset at cycle 2000 while buffered | Clear pending state, count discarded beats, require accepted = delivered + discarded after drain |
| M5 | Coverage goals | Each lane must stall, retire, finish packets and transmit a partial final beat. Require contention and a gap within a packet |

Synchronous active-low reset clears validity and ownership. Payload bits have no meaning while invalid. The test drives on the falling edge and observes settled signals before the rising edge. The DUT samples on the rising edge.

**Your change** — Record each lane's wait in completed packets. With all four lanes continuously queued, bound the number of other completed packets before service. Explain why a bound in clock cycles needs additional assumptions.
