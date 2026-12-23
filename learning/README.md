# From a circuit sketch to a verification plan

[Portfolio](../README.md) · [RTL workbook](design/README.md) · [DV workbook](verification.md) · [Interview practice](interview.md) · [Lab journal](journal.md) · [UVM guide and labs](uvm/README.md)

Start with one bit. **RTL** describes the hardware that transforms and stores bits. **Design verification (DV)** asks what the hardware must do, creates inputs and checks the observed results against that expectation. You will do both jobs in every lab.

## Set up once

On Debian 13, run the following in a terminal. GTKWave is optional. Use a path without spaces.

```bash
sudo apt-get update
sudo apt-get install -y git make g++ python3 verilator yosys gtkwave
git clone https://github.com/saxenamohitandmani-cell/axi4-ip-dv-signoff.git
cd axi4-ip-dv-signoff
verilator --version
yosys -V
make design
```

If you already have the repository, start in its root on the branch containing this guide. The tested tools were Verilator 5.032 and Yosys 0.52. The first build compiles C++ and can take a few minutes. Four `PASS step` lines mean the reference circuits worked. Open `sim_out/design/design.vcd` in GTKWave, select `tb_design`, add `clk rst_n valid ready data q` and zoom to fit.

## First session · about 30 minutes

1. **Predict.** For 0000 0011 count the ones. An odd count should produce 1. What changes if you flip bit 0?
2. **Build.** Run `make practice`. Open `practice/my_rtl.sv`. Only edit `parity8` today. Run `make try STEP=1` before editing. Read the first mismatch. Then implement parity and run it again.
3. **Check.** Explain why all 256 byte values can be tested. Add 0101 0101 to your notes with the expected output and how you computed it.
4. **Connect.** Run `make first MASK=1`. The decoder recovers the original word. Try `MASK=3`. Explain why the second result must be discarded.

Your draft survives `make clean`. The `practice/` directory is ignored by Git. When ready to share your own implementation, copy it into a new, named directory on your own branch and commit it with its tests. Keep a [journal](journal.md) from day one.

## Progress by demonstrated skill

| Stage | Design task | Verification task | Move on when you can… |
|---|---|---|---|
| 1 · [Gates and flops](design/README.md) | Draw an XOR tree and a register with enable | Exhaust a byte, check reset priority and hold | Predict a waveform before you run it |
| 2 · [Control](design/README.md) | Build a one-word stage and a packet state machine | Exercise stalls, replacement, idle cycles and wrap | Explain the state before and after an edge |
| 3 · [SECDED](../projects/secded/README.md) | Derive parity groups | Inject faults, write a checker, read a proof | Explain what the proof assumes and covers |
| 4 · [Packet mux](../projects/axis_packet_mux/README.md) | Separate storage, selection and output logic | Track four queues and check fairness | Reproduce and isolate an ordering bug |
| 5 · [Asynchronous FIFO](../projects/async_fifo/README.md) | Derive Gray pointers and reset release | Stress two clocks and inspect pointer lag | Explain why physical CDC checks remain |
| 6 · [Verification architecture](verification.md) | Define the contract at each interface | Use classes, constraints, coverage and UVM | Trace an item from sequence to checker |
| 7 · [AXI4 capstone](../AXI4.md) | Follow an address through the FIFO, control and RAM | Work through RAL, assertions, regression and closure | Defend one fix, one coverage gap and one residual risk |

A reasonable starting pace is one stage a week. Repeat a stage until you can make a small change independently. Use the existing [AXI4 study plan](../docs/00_learning_path.md) for deeper work after stage 6.

## Reading any RTL module

On paper make four columns headed **Inputs**, **Stored state**, **Combinational decisions**, **Outputs**. Place each signal in a column. Circle the signals assigned on a clock edge. For each one, write the reset value, update condition and hold condition. Trace one successful operation, one stall and one reset. Only then open the testbench.

If a command fails, read the first error above the final Make message. A tool missing from PATH is a setup issue. A `$fatal` with expected and actual data means a checker found a difference. Save the seed, command, versions and failing cycle before editing anything.
