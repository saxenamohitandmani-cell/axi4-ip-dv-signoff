# 05 - UVM Environment

> Phase 5. The design goals were: reusable agent, pipelined (realistic) driver, a scoreboard that is *correct* under concurrency, a register model, and stimulus controlled by knobs.

## 1. Structure

```
tb/uvm/
├── agent/   (reusable, knows nothing about this DUT)
│   axi4_if.sv            interface + clocking blocks drv_cb / mon_cb
│   axi4_types.svh        enums + INDEPENDENT address/lane arithmetic
│   axi4_seq_item.svh     one burst: rand fields, constraints, response, annotations
│   axi4_agent_cfg.svh    outstanding limits, ready-stall %, W-before-AW
│   axi4_driver.svh       pipelined master: one thread per channel
│   axi4_monitor.svh      reassembles bursts from handshakes only
│   axi4_agent.svh
├── env/     (DUT-specific)
│   axi4_env_cfg.svh      memory map, switches
│   axi4_ref_model.svh    spec-level "which response should this burst get"
│   axi4_scoreboard.svh   responses + data (history window) + CSR model
│   axi4_coverage.svh     6 covergroups
│   axi4_reg_model.svh    RAL: 6 registers + uvm_mem
│   axi4_reg_adapter.svh  reg2bus / bus2reg + CSR filter for the predictor
│   axi4_env.svh
├── seq/     knobs + sequence library
├── test/    test library (mostly knob profiles)
└── top/tb_top.sv
```

## 2. Data flow

```
sequence --item--> sequencer --get()--> driver ==AXI==> DUT
   ^                                       |
   +------ response_handler <-put_response-+         monitor --ap_start--> scoreboard (in-flight writes)
                                                             --ap--------> scoreboard, coverage,
                                                                           csr_filter -> predictor -> RAL
```

## 3. Things worth understanding (interview material)

### 3.1 Clocking blocks remove TB races
The first smoke TB sampled DUT outputs straight after `@(posedge clk)`. Verilator resumed the TB *after* the flops had updated, so it saw a handshake that never happened, and `AXI_R_STABLE` fired. In the UVM interface, `drv_cb` samples inputs at `#1step` (the value just **before** the edge) and drives outputs `#1` **after** the edge. The driver only ever does `@(vif.drv_cb)` and `vif.drv_cb.x <= v`, so the race cannot happen.

### 3.2 A pipelined driver (`get()` + `put_response()`)
`get_next_item()` / `item_done()` allows only one burst at a time. Real masters keep many bursts in flight, and the DUT's FIFOs only get exercised that way. The driver therefore takes items with `get()`, hands them to five per-channel threads, and returns the response asynchronously with `put_response()`. Semaphores limit the number of outstanding bursts.

Every loop blocks **only** on `@(vif.drv_cb)`; it uses `try_get()` on mailboxes. That keeps every drive aligned to a clock edge. If a loop blocked on a mailbox, it could wake up between edges, and its first drive would land one cycle late.

### 3.3 Response handler in the base sequence
A sequence that fires 2000 bursts must not wait for each one (`send_nb()`), but sometimes it needs one specific answer (`send_b()`). `use_response_handler(1)` plus a map from transaction ID to response gives both. If you don't do this, the sequencer's response queue overflows after 8 responses.

RAL calls are made **without** `.parent(this)`. Otherwise RAL would wait for its response in `get_response()`, while our handler swallows it, and the sequence would hang.

### 3.4 The monitor never looks at the driver
It rebuilds bursts using AXI rules only: W beats belong to the oldest AW without data, B matches by ID, R matches by ID. It handles W-before-AW (early beats are buffered) and interleaved read data. A monitor that peeks at the driver can't catch a driver bug. See debug-lab bugs 12 and 13.

### 3.5 Scoreboard: the history window
Reads and writes are not ordered in AXI. For every byte the scoreboard keeps (cycle, value) entries, committed at the W handshake cycle. For read beat *i*, the DUT sampled memory somewhere in `[previous handshake, this handshake)`, so any value the byte held in that window is correct, and nothing else is.

Reads are checked only after every write that started before them has completed (`pending_rd`), otherwise some W beats could still be missing from the history.

`cg_hazard` counts how often a read really had two legal answers. If it is 0, the collision test never created a hazard.

### 3.6 Independent reference model
`axi4_types.svh` computes beat addresses with modulo arithmetic and lane masks by scanning bytes. The RTL uses masks and shifts. `axi4_ref_model.svh` derives responses from the **spec table** (docs/01 §3.5). If the TB reused RTL functions, a misunderstanding of the spec would be in both and never detected.

### 3.7 RAL
- Explicit prediction: the monitor feeds the `csr_filter`, which feeds `uvm_reg_predictor`. Auto-predict is off. The filter passes only OKAY, single-beat CSR accesses, so memory traffic never reaches the predictor.
- Volatile fields (`STATUS`, counters) have `set_compare(UVM_NO_CHECK)`. They are checked against the scoreboard model in `axi4_csr_counters_seq` instead.
- `CTRL.CNT_CLR` is `WO` with no compare, because the mirror would otherwise "remember" the 1 that was written.
- The bit-bash and access tests exclude registers with side effects (`NO_REG_BIT_BASH_TEST`).
- Backdoor paths are set (`tb_top.dut.u_csr.*`, `u_ram.mem`). `peek`/`poke` need `+acc` and the UVM DPI.

### 3.8 Knobs
`axi4_knobs` holds weights and percentages. Tests set a *profile*, and `+KNOB_X=N` on the command line wins. That is what makes `ai/cdg_loop.py` possible: it closes coverage by editing knobs, not code.

## 4. Running

```bash
make sim TEST=axi4_rand_test SEED=42                      # one test
make sim TEST=axi4_wrap_test SEED=7 VERB=UVM_HIGH         # more messages
make sim TEST=axi4_rand_test PLUSARGS="+KNOB_NUM_TXN=2000 +KNOB_HOT_PCT=50"
make gui TEST=axi4_err_test SEED=3                        # GUI with waves + class debug
```

Useful UVM plusargs: `+UVM_OBJECTION_TRACE`, `+UVM_PHASE_TRACE`, `+UVM_CONFIG_DB_TRACE`, `+UVM_MAX_QUIT_COUNT=1`, `+uvm_set_verbosity=uvm_test_top.env.sb,_ALL_,UVM_HIGH,run`.

## 5. Status

The whole UVM environment compiles and elaborates **with 0 errors in slang** against the Accellera UVM library (`make sv_check`). It has **not** been simulated in this repository's build environment, because no UVM-capable simulator was available. Your first Questa run is the real bring-up. Expect to fix a few things, and use docs/08 for it.

## 6. Exercises
1. Add a **reset-in-the-middle** test. The driver and monitor must flush their queues, and the scoreboard must forget in-flight bursts. Which assertions need `disable iff` changes?
2. Make the agent **passive** (`is_active = UVM_PASSIVE`) and attach it to a second interface. What still works?
3. Add a second master agent and an `axi4_interconnect` model. Which scoreboard assumptions break?
