# 04 - Assertions and Formal Verification

> Phase 4. Assertions are the cheapest checker you will ever write. One property checks a rule in **every** cycle of **every** test, and the same property can be **proven** by a formal tool.

## 1. Three layers

| Layer | File | Sees | Typical rule |
|---|---|---|---|
| Black-box protocol checker | `sva/axi4_protocol_checker.sv` | only the AXI ports | "VALID stays high until READY" |
| White-box DUT assertions | `sva/axi4_mem_slave_sva.sv` + `axi4_mem_slave_bind.sv` | internal signals (bind) | "AW FIFO count matches its flags" |
| Formal harness | `formal/*` | free inputs + assumptions | "for **all** legal masters, data read = data written" |

The checker is **reusable**: it knows nothing about this DUT, so it can go on any in-order AXI4 slave. The white-box file is **DUT-specific**.

## 2. Writing good SVA: the patterns used here

```systemverilog
// 1. Implication with disable on reset - the default shape
AXI_R_STABLE: assert property (@(posedge aclk) disable iff (!aresetn)
  rvalid && !rready |=> rvalid && $stable({rid, rdata, rresp, rlast}))
  else $error("AXI_R_STABLE: ...");            // rule ID first -> greppable, triage-able

// 2. Modelling code + a simple property (instead of an unreadable sequence)
//    The checker keeps tables of outstanding AW/AR and checks against them:
AXI_R_LAST: assert property (... rvalid && (rburst_cnt < ar_cnt) |-> rlast == (rbeat == ar_len_tbl[r_ptr]));

// 3. Bounded liveness with a counter (portable to every simulator)
AXI_LIVE_RVALID: assert property (... r_wait < MAX_WAIT);

// 4. Gating a group at run time (error-injection tests)
disable iff (!aresetn || !chk_master_legal)
```

Rules of thumb:

- **One rule per property, with a rule ID in the label and the message.** `ai/triage.py` clusters failures by that ID.
- Prefer `|=>` + `$stable` over long `##` sequences: they are easier to read and debug, and every tool supports them.
- Every important assertion has a **cover** next to it. If the cover is never hit, the assertion never really ran (it passed vacuously).
- The checker is attached to the **interface** in `tb_top`. White-box SVA is attached with **bind**, so the RTL source stays clean.

## 3. Rule list

| Group | Rules |
|---|---|
| Stability | `AXI_{AW,W,B,AR,R}_STABLE` |
| Reset | `AXI_RST_SLAVE_VALID`, `AXI_RST_MASTER_VALID` |
| Master legality (gated) | `AXI_{AW,AR}_{BURST_RSVD,SIZE,WRAP_LEN,WRAP_ALIGN,4K,FIXED_LEN}` |
| Write ordering | `AXI_W_LAST`, `AXI_B_AFTER_W`, `AXI_B_ID`, `AXI_B_NO_EXOKAY` |
| Read ordering | `AXI_R_AFTER_AR`, `AXI_R_ID`, `AXI_R_LAST`, `AXI_R_NO_EXOKAY` |
| Liveness | `AXI_LIVE_{AWREADY,WREADY,ARREADY,BVALID,RVALID}` |
| X checks | `AXI_X_VALIDS`, `AXI_X_B`, `AXI_X_R` |
| White box | `WB_*`: FIFO flags, FSM legality, beat bounds, no memory write on error/protect, response = cause, counter step and clear priority |
| Covers | `COV_*`, `WB_COV_*`: back-pressure on each channel, W before AW, ≥3 outstanding, 256-beat read, FIFO full, R/W same word, clear during increment |

## 4. Formal flows

### 4.1 Open-source (`formal/axi4_mem_slave_oss.sby`)

Open-source Yosys only understands **immediate** assertions. So `axi4_mem_slave_fv.sv` re-states the key properties inside `always` blocks, using `$past`. It has two configurations:

- **default (`proto`)**: an unconstrained master (any burst, any address, illegal ones included), with only the handshake rules assumed. It proves the slave-side protocol: stability, IDs, RLAST, B only after its data, W never accepted before its AW.
- **`FV_DATA`**: legal memory bursts only. It proves **end-to-end data integrity** with a **symbolic address**: `(* anyconst *) fv_word` is one arbitrary word, and a shadow register tracks what was written there. Because the solver may choose *any* word, a proof covers *all* words at once. The read check uses the same "old or new value" window as the UVM scoreboard.

```bash
sby -f formal/axi4_mem_slave_oss.sby                 # all tasks
sby -f formal/axi4_mem_slave_oss.sby bmc_data        # one task
```

### 4.2 Tabby CAD / Verific (`formal/axi4_mem_slave_verific.sby`)

This flow proves the **real concurrent SVA files**, the same ones simulation uses, under `axi4_master_assumes.sv`. That is assume-guarantee: in simulation the master rules are assertions on the TB; in formal they are assumptions on the free inputs.

```bash
sby -f formal/axi4_mem_slave_verific.sby             # bmc, prove, cover
```

**Vacuity check:** always run `cover` next to `prove`. A proof that passes while its covers are unreachable proves nothing.

## 5. Results obtained while building this project

Run in a Linux container with open-source Yosys 0.33 and the ABC engines. Tabby, Yices and Verific were not available there, so section 4.2 was compile-checked with slang but **not run**. Run it on your Tabby installation.

| Task | Engine | Result |
|---|---|---|
| protocol BMC, 20 cycles | `abc bmc3` | **no counterexample** (34 s) |
| data integrity BMC | `abc bmc3` | **no counterexample up to 11 cycles** (deeper runs are exponential; with Yices on Tabby go to 20+) |
| protocol unbounded proof | `abc pdr` | **proved** (118 s) |

### Formal findings while building (keep these as lessons)

1. **The solver ran out of memory** on the first attempt. Cause: `nbytes * (len + 1)`, a 32-bit multiplier inside the address arithmetic. It was rewritten as `(len + 1) << size`, which is identical logic, fewer gates, and quick to solve. *Lesson: write RTL that formal tools (and synthesis) like.*
2. **A counterexample at cycle 9 in the data proof.** In the tiny 32-byte formal memory, an INCR burst can run past the end and **alias** to word 0. The harness did not model that aliasing, so it reported a mismatch. The DUT was behaving as specified (region decoded on the start address). The fix was an assumption that mirrors the 4 KB rule. *Lesson: a counterexample is either a design bug, a checker bug, or a missing assumption. Decide which from the spec.*
3. **Tool bug, avoided.** Yosys 0.33 cannot parse `import pkg::*`, so the RTL uses explicit `axi4_mem_pkg::` scoping.
4. **Local solver packages were broken** (Ubuntu's boolector and z3 builds with Yosys 0.33 smtbmc). The ABC engines (`bmc3`, `pdr`) need no SMT solver and worked. *Lesson: when one engine is unavailable or stuck, try another family of engine (SAT-based ABC vs SMT-based smtbmc).*

## 6. Exercises

1. Add a **liveness** proof: assume BREADY/RREADY are eventually high (fairness, `s_eventually`), then prove `AXI_LIVE_*` in the Verific flow.
2. Run `sby ... prove` on the data configuration. If induction fails, read the induction counterexample: it starts from an *unreachable* state. Add the helper assertion that rules that state out (for example, the FIFO count equals the model's outstanding count).
3. Inject debug-lab bug 07 (FIFO overflow) and run the protocol BMC. How many cycles does the counterexample need? Compare that with simulation.
