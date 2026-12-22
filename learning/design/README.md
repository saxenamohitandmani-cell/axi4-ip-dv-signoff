# RTL workbook · four circuits from scratch

[Path](../README.md) · [Starter](starter.sv) · [Testbench](tb_design.sv) · [Worked solutions](reference.sv)

Run `make practice` once. Edit **practice/my_rtl.sv**. Run `make try STEP=1` through `STEP=4` separately, then `make try` for all four. Use `make design STEP=3` to compare the reference waveform with your attempt. Waveforms live in `sim_out/practice/design.vcd` and `sim_out/design/design.vcd`. The synthesis reports sit beside them in `synth.log`.

## The minimum SystemVerilog vocabulary

| Construct | Hardware meaning | Common mistake |
|---|---|---|
| `logic [7:0] data` | Eight bits, numbered 7 down to 0 | Using a width too small for the maximum value |
| `assign y = sel ? a : b` | A multiplexer that continuously selects one input | Expecting it to remember the previous value |
| `always_comb` and `=` | Combinational logic reevaluated when inputs change | Missing assignments on a path can infer a latch |
| `always_ff @(posedge clk)` and `<=` | Flip-flops sample inputs on a rising edge and update together | Reading the newly assigned value in the same clocked block |
| `if (!rst_n)` inside a rising-edge-only block | Active-low synchronous reset | Assuming it clears without a clock |
| `8'ha5` and `'0` | An eight-bit hexadecimal constant and an all-zero value sized to the destination | Treating X, Z or invalid payloads as reliable zeros |

## 1 · Parity

Draw four XOR gates for neighboring pairs of bits. Combine their four outputs using two more XOR gates and finish with one XOR. The hardware has seven XOR operations and a balanced implementation can have three logic levels. Try 00, 01, 03 and FF in hex. You should get 0, 1, 0 and 0.

**Write it.** First use individual XORs. Then use a reduction operator. Read the testbench's `$countones` expression. Why is that a useful second way to compute the same result? Check the parity module in the synthesis log. Count flip-flops. Expect zero.

## 2 · Register with enable

```mermaid
flowchart LR
    D[New data] --> M{Enable}
    M --> R{Reset active}
    Z[Zero] --> R
    R --> Q[Eight flip-flops]
    Q -->|Old value| M
    C[Rising clock edge] --> Q
```

Work out the next value of Q **before** writing RTL. If reset is active, choose zero. Otherwise, when enabled choose the input. On all other edges keep Q. A synthesizer can map the feedback mux to a flip-flop with an enable.

| Edge | rst_n | Enable | Data | Q after edge |
|---|---|---|---|---|
| 1 | 0 | 1 | FF | 00 |
| 2 | 1 | 1 | A5 | A5 |
| 3 | 1 | 0 | 3C | A5 |
| 4 | 0 | 0 | 00 | 00 |

**Write it.** Put the reset test first. Omit the final else in the clocked block to hold Q. Then add an enable guard before reset deliberately. Identify the first test that distinguishes your change. Restore reset priority.

## 3 · A one-word pipeline

An input transfer occurs when both `in_valid` and `in_ready` are high at the rising edge. The same rule applies to the output. The stage stores a valid bit plus one byte. Payload is meaningful only while valid.

| State before edge | Receiver ready | Incoming word | Transfer at edge | State after edge |
|---|---|---|---|---|
| Empty | 0 | A5 | Accept A5 | Full A5 |
| Full A5 | 0 | 3C | None | Full A5 |
| Full A5 | 1 | 3C | Send A5 and accept 3C | Full 3C |
| Full 3C | 1 | None | Send 3C | Empty |

**Derive READY.** The stage can accept if empty or if the old word leaves on this edge. Gate acceptance during reset. Only update valid when the stage can accept. Store the input data on acceptance. The testbench prints values **after** updates, so use the pre-edge waveform for transfer decisions.

**Design trade-off.** This small stage has a combinational path from output READY to input READY. Chaining many stages can create a long path. Find how two slots per lane remove that path in the [packet mux](../../projects/axis_packet_mux/rtl/axis_packet_mux.sv). Compare one-cycle latency with one beat per cycle throughput.

## 4 · State machine and counter

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> RECEIVING: accepted nonfinal beat
    RECEIVING --> RECEIVING: accepted nonfinal beat
    RECEIVING --> IDLE: accepted final beat
    IDLE --> IDLE: accepted single beat
```

Any cycle without a transfer holds the state. Reset clears the state and the four-bit packet count. A transferred final beat increments the count. A single-beat packet starts and ends on the same edge. After 16 packets the count wraps to zero.

**Write it.** Decide how many state bits you need. Write a two-row transition table, then use an enum and a clocked block. Keep packet counting separate from `busy`. Explain why incrementing on `last` alone double-counts under backpressure.

## Beyond a passing simulation

- Read `synth.log` and compare how many bits of state you predicted with the mapped cells. A tool may optimize constants, merge logic or map an enable into a cell.
- Draw the path from one register's output through logic to the next register's input. Setup requires a value to arrive early enough before the capture edge. Hold requires it to remain stable long enough after that edge. A simplified setup budget with zero skew is clock period minus clock-to-Q, setup and uncertainty.
- Example with a 2 ns period, 0.15 ns clock-to-Q, 0.10 ns setup and 0.05 ns uncertainty gives 1.70 ns for logic and routing. A 1.90 ns path misses by 0.20 ns. Sketch a pipeline cut, update the expected latency and retest. A real frequency claim requires a target library, constraints and static timing analysis.
- **Independent extension** — Make the register 16 bits wide with two byte enables. Before coding, predict Q for 1234 followed by ABCD with only the low byte enabled. Expect 12CD. Add reset, both disabled and both enabled cases to your own testbench. Compare with WSTRB handling in the [AXI4 RAM](../../rtl/axi4_mem_ram.sv).
