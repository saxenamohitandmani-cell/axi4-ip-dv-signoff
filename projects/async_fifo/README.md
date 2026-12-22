# 03 · Dual-clock asynchronous FIFO

[Learning path](../../learning/README.md) · [RTL](rtl/async_fifo.sv) · [C++ clock driver and scoreboard](tb/test.cpp)

A fast producer and an unrelated consumer exchange ordered words. The default FIFO holds 16 words of 32 bits. Set `ADDR_BITS` to at least 2. Depth is always a power of two. The supplied test checks the default configuration.

```mermaid
flowchart LR
  W[Write pointer] -->|Registered Gray| WS[Two read-clock flops]
  WS --> E[Empty check]
  R[Read pointer] --> E
  R -->|Registered Gray| RS[Two write-clock flops]
  RS --> F[Full check]
  W --> F
```

## Derive the hardware

First read the [single-clock FIFO](../../rtl/axi4_mem_fifo.sv). A four-entry FIFO needs two address bits plus one wrap bit. Equal pointers mean empty. One extra lap means full. In a single clock domain both pointers are immediately available.

Now imagine a binary pointer moving from 011 to 100. Three wires change, and the destination might sample a mixture. Compute `gray = binary ^ (binary >> 1)`. This transition becomes 010 to 110. Register that value before crossing. Two destination flip-flops reduce the chance that metastability propagates. A slow receiver can skip codes, so apply the one-bit-change assertion at the source.

For depth four, binary 001 and 101 refer to the same slot one lap apart. Their Gray values are 001 and 111. This explains the **two high bits** inverted by `FULL_MASK`. Synchronization delays can make flags pessimistic. A just-written word takes time to become visible.

The RAM has a clocked write and an asynchronous read. The read word is usable while `rvalid` is high. Advance on the local rising edge only if VALID and READY are both high. A shared active-low reset flushes both domains, with asynchronous assertion and two local release stages. Do not independently reset one side.

## Verification plan

```bash
make async_fifo SEEDS=1 WAVES=1
gtkwave sim_out/portfolio/async_fifo/fifo_2_7.vcd
```

| ID | Scenario | Failure detector |
|---|---|---|
| F1 | Write/read half periods 2/7 and 7/2, offset by one tick | Reference queue checks overflow, underflow, order and payload |
| F2 | 3/5 and 4/4 with aligned first edges | Require simultaneous accepted operations and sample both sides before either clock changes |
| F3 | Fill, drain, random stalls, repeated wrap | Require both boundaries and at least 256 reads for each setting. SVA checks source Gray steps and stalled data |
| F4 | Reset when full and drain at end | Exactly 16 words flushed. Writes = reads + flushed, final queue empty |

**Implementation boundary** — Simulation cannot demonstrate analog metastability behavior. Hardware integration needs CDC and reset-domain analysis, synchronizer placement, Gray-bus skew and delay constraints, memory mapping review and timing closure in the target technology.

**Your change** — Parameterize the scoreboard depth and run with `ADDR_BITS=2`. Predict when full deasserts after the first read. Separate the actual queue depth from the writer's delayed view.
