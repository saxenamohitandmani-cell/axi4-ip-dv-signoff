# Digital design & verification · SystemVerilog portfolio

[Start here](learning/README.md) · [Write your first RTL](learning/design/README.md) · [Debug a failure](learning/verification.md) · [Interview practice](learning/interview.md) · [AXI4 project](AXI4.md) · [UVM guide and labs](learning/uvm/README.md)

Four hardware projects explore how to design a circuit, test its contract and explain the evidence. The [RTL workbook](learning/design/README.md) begins with an eight-bit parity circuit and ends with a packet state machine. Each project connects a design decision to a failure you can reproduce.

| Project | RTL focus | Verification focus | Run from the root |
|---|---|---|---|
| [01 · SECDED codec](projects/secded/README.md) | 32-bit memory protection, parity networks and syndrome decoding | Fault injection, constrained randomization and symbolic proof | `make secded` |
| [02 · AXI4-Stream packet mux](projects/axis_packet_mux/README.md) | Four sources, buffering, packet ownership and round-robin priority | SystemVerilog queues, backpressure, SVA and fairness | `make axis_packet_mux` |
| [03 · Asynchronous FIFO](projects/async_fifo/README.md) | Gray pointers, resets and clock-domain crossing | Multi-clock stimulus, C++ scoreboard and assertions | `make async_fifo` |
| [04 · AXI4 memory slave](AXI4.md) | Burst addressing, RAM, registers and outstanding transactions | UVM, RAL, coverage, formal, regression and 16 debug cases | `make smoke` |

## Try one experiment

With Verilator 5, GNU Make and a C++ compiler installed, run the following from the repository root. The [setup guide](learning/README.md) includes installation and waveform instructions.

```bash
make first WORD=12345678 MASK=1
make first WORD=12345678 MASK=3
```

The first run flips one bit and recovers `12345678`. The second flips two bits. Look for `uncorrectable=1` and discard the returned data. Open `sim_out/portfolio/first/first.vcd` to inspect the signals.

## Build, verify and debug

```bash
make design                           # Simulate and synthesize four reference circuits
make practice                         # Create your own draft once
make try STEP=1                       # Check your draft, initially fails by design
make portfolio                        # Three companion IPs, three seeds and ECC proof
make axis_packet_mux SEEDS=7 WAVES=1  # Replay one seed with a waveform
make debug_demo LAB=async_fifo        # Reproduce a specific fault in an isolated copy
make smoke SEED=1                     # Original AXI4 smoke test
```

The companion regression uses Verilator and Yosys. For a waveform, select one seed because later runs reuse the same filename. `make clean` removes simulation output and temporary debug copies. Personal drafts in `practice/` survive. The AXI4 RTL, file lists, testbenches and original Make targets retain their root paths.

## Verification evidence

Local baseline with Verilator 5.032 and Yosys 0.52. Companion seeds were 1, 7 and 1234. These counts describe specific checks, not a coverage percentage.

| Scope | Observed result |
|---|---|
| RTL exercises | Four reference exercises passed, including all 256 byte values |
| SECDED | 36 clean, 1,404 single-bit and 26,676 double-bit cases per seed. Yosys SAT proved the stated fault model |
| Stream mux | 3,193 / 3,189 / 3,204 output beats checked respectively, with nine outstanding beats flushed by reset per seed |
| Async FIFO | All 12 clock and seed combinations passed, including full reset and simultaneous transfers |
| Companion IPs | RTL lint, synthesis and structural checks passed. All three injected faults triggered their intended diagnostics |
| AXI4 | Lint and seed 1 smoke passed with 622 checks. See the [original verification record](AXI4.md) for earlier runs |
| Class-based benches | pyslang 12.2.0 elaborated the SECDED class bench and AXI4 UVM environment. Questa simulation remains open |

The open-source checks do not establish target timing, physical CDC closure or full functional coverage. Keep your own [engineering record](learning/journal.md) when extending the designs.

[MIT license](LICENSE)
