# 03 - RTL Design Notes

> Phase 3. Why the RTL looks the way it does. Read it together with the source: every module has a header comment.

## 1. File map

| File | Role |
|---|---|
| `rtl/axi4_mem_pkg.sv` | constants plus pure functions: `next_beat_addr`, `beat_lane_mask`, `burst_error_cause` |
| `rtl/axi4_mem_fifo.sv` | FWFT FIFO (AW/AR request buffer = the outstanding depth) |
| `rtl/axi4_mem_wr_ctrl.sv` | write engine FSM: IDLE → DATA → RESP |
| `rtl/axi4_mem_rd_ctrl.sv` | read engine: IDLE → DATA with a registered R output stage |
| `rtl/axi4_mem_ram.sv` | 1W1R RAM, byte enables, asynchronous read |
| `rtl/axi4_mem_csr.sv` | registers with the priority rules |
| `rtl/axi4_mem_slave.sv` | top level: wiring only |
| `rtl/lint_waivers.vlt` | every lint waiver, each with its reason |

## 2. Key decisions

1. **Classify a burst once, when it starts.** `burst_error_cause()` runs on the FIFO head, and the result is registered (`cause_q`). Everything after that (memory write enable, response, read-data mux) depends on one registered signal. This is simpler to verify, and the white-box SVA can check it directly (`WB_BRESP_MATCHES_CAUSE`).
2. **Count beats with AxLEN, never with WLAST.** A slave that trusts WLAST can be pushed out of sync by a broken master. Here WLAST is only checked, by the protocol checker.
3. **Registered R stage with `stage_free = !rvalid || rready`.** This is the standard "pipeline register with back-pressure" pattern. It gives 1 beat per cycle, and it never changes the payload while `RVALID && !RREADY`. Bug 05 in the debug lab breaks exactly this condition.
4. **READY does not depend on VALID** (`AWREADY = !full`). This avoids combinational loops between master and slave and makes the timing easy.
5. **Defensive strobes.** `mem_wbe = WSTRB & valid_lanes`, so a master that asserts strobes on invalid lanes cannot corrupt neighbouring bytes.
6. **A shift, not a multiplier**, for the wrap window: `(len+1) << size`. This was found during formal (docs/04, finding #1): the multiplier version made the solver run out of memory. It also saves area.
7. **Explicit `axi4_mem_pkg::` scoping instead of `import`.** Open-source Yosys 0.33 does not support package imports. Explicit scoping works in every tool and many style guides prefer it anyway.
8. **Synchronous active-low reset** on all control flops. Storage (FIFO entries, RAM) has no reset, because only valid entries are ever read. This saves area.

## 3. Write engine timing

```
cycle      0     1     2     3     4     5
AWVALID   _/‾‾‾\___________________________
AWREADY   ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾   (FIFO not full)
state      IDLE  IDLE  DATA  DATA  RESP  IDLE
WREADY    ___________/‾‾‾‾‾‾‾‾‾‾‾\_________
WVALID    ___________/‾‾‾‾‾‾‾‾‾‾‾\_________   2-beat burst
BVALID    _______________________/‾‾‾‾‾\___
BREADY    ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
```

## 4. Read engine timing

```
cycle      0     1     2     3     4     5     6
ARVALID   _/‾‾‾\_______________________________
state      IDLE  IDLE  DATA  DATA  DATA  IDLE
RVALID    _________________/‾‾‾‾‾‾‾‾‾‾‾\_______   2 beats
RREADY    ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
RLAST     _______________________/‾‾‾‾‾\_______
```

## 5. Quality gates run on this RTL

| Gate | Tool | Result |
|---|---|---|
| Lint `-Wall` (3 parameter sets) | Verilator 5.020 | clean (waivers in `lint_waivers.vlt`) |
| Synthesis | Yosys 0.33 | synthesizes; no latches; the 4 KB RAM maps to ~33k flops (replace with an SRAM macro) |
| Smoke test, 5 seeds | Verilator + all SVA | PASS (622 checks) |
| Full SV/UVM elaboration | slang | 0 errors |

## 6. Exercises

1. **SRAM macro.** Replace `axi4_mem_ram` with a RAM that has 1 cycle of read latency. The read controller now needs a prefetch stage to keep 1 beat per cycle. Which assertion fires first if you get it wrong?
2. **Back-to-back bursts.** Remove the 2-cycle gap between read bursts: pop the next AR while the last beat is in the output stage. Prove it with the formal harness.
3. **Interleaving.** Make the slave return reads out of order across IDs. Which checker rules (`AXI_R_ID`) stop being valid, and how does the monitor (which already matches by ID) handle it?
