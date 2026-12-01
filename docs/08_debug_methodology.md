# 08 - Debug Methodology

> Phase 8. Debugging is a skill you can learn, not a talent. It is a loop: **observe → localise → hypothesise → prove → fix → protect**. The debug lab (`debug_lab/`) gives you 16 bugs to practise it on.

## 1. The method

| Step | Question | Tools |
|---|---|---|
| 1. Reproduce | Can I make it fail on demand? | same test + seed; `--rerun-failed` |
| 2. First failure | Which check fired **first**, and when? | `grep -n "UVM_ERROR\|\*\* Error" sim.log \| head -1`, triage.py |
| 3. Classify | Protocol? Data? Response? Hang? X? Randomisation? | the rule ID / message tag (table below) |
| 4. Localise in time | What happened in the 20 cycles before? | waves around the error time; `+UVM_VERBOSITY=UVM_HIGH` |
| 5. Localise in space | Which block produced the bad value? | follow the signal backwards: output → register → its enable/data cone |
| 6. DUT or TB? | Is the *spec* violated, or the *checker* wrong? | re-read the spec section; does a second checker agree? |
| 7. Prove | Can I predict the failure for another seed/input? | write the minimal directed test, or a formal property |
| 8. Fix + protect | Will this bug ever come back unnoticed? | add an assertion/cover/test that targets it |

**Rule:** debug the **first** error only. Later errors are usually consequences of it.

## 2. Symptom → first place to look

| Tag | Meaning | Look at |
|---|---|---|
| `AXI_*_STABLE` | VALID dropped or payload changed | who drives it: TB driver (clocking block?) or RTL output stage |
| `AXI_R_LAST`, `AXI_W_LAST`, `MON_R` | beat counting | `beat_q`, `len_q`, `== len` comparisons |
| `AXI_B_ID`, `AXI_R_ID`, `DRV_B` | ID / ordering | registered vs. live ID (`id_q` vs. FIFO head) |
| `AXI_LIVE_*`, TIMEOUT | hang | which channel has VALID high and READY low forever; FIFO flags, FSM state |
| `AXI_X_*`, `AXI_RST_*` | X / reset | the missing reset, or an uninitialised memory; trace the X back |
| `AXI_*_BURST/SIZE/WRAP/4K` | illegal **stimulus** | sequence constraints; forgot to turn off `chk_master_legal`? |
| `WB_*` | internal invariant broken | the named block; this is closest to the root cause |
| `SB_DATA` | wrong data | address, beat and lane in the message → last write to that byte |
| `SB_BRESP/SB_RRESP` | wrong response | expected cause vs. `cause_q` |
| `RAND` | constraint conflict | the solver report; knobs at the top of the log |
| `NOCFG`, `NOVIF` | config_db | `+UVM_CONFIG_DB_TRACE` |

## 3. Questa debug toolbox

```bash
make gui TEST=axi4_rand_test SEED=1234         # waves + class debug + assertion debug
vsim -c ... +UVM_VERBOSITY=UVM_HIGH +UVM_OBJECTION_TRACE +UVM_PHASE_TRACE
```

In the GUI or transcript:

```tcl
log -r /*                         ;# record everything (wave.do does this)
run 12345ns                       ;# stop just before the failure
examine /tb_top/dut/u_rd_ctrl/beat_q
assertion fail -r /               ;# list failed assertions
assertion report -recursive /     ;# pass/fail counts per assertion
view assertions                   ;# assertion browser; double-click -> waves (needs -assertdebug)
classinfo / ;  uvm component -tops  ;# class debug (needs -classdebug)
coverage report -details -cvg     ;# live coverage
```

`-assertdebug` shows **which part** of a property failed (antecedent matched; consequent failed in cycle N). Use it on every SVA failure.

## 4. Three real bugs found while building this project

These were not planted. They happened.

1. **TB race (smoke TB).** The TB sampled `rvalid` straight after `@(posedge aclk)`. Verilator resumed the TB *after* the flops had updated, so the TB "saw" a handshake one cycle early and dropped `rready`. `AXI_R_STABLE` fired at 125 ns.
   *Found by:* the protocol checker plus a wave dump.
   *Fix:* drive and sample at negedge in the directed TB; clocking blocks in UVM.
   *Lesson:* a failure on the very first transaction is usually TB timing, not RTL.
2. **Static variable lifetime (smoke TB).** Queues declared inside a loop in a *static* `initial` block were never re-created, so burst 2 sent 8 beats for AWLEN = 3. `AXI_W_LAST` fired.
   A first fix (`automatic`) did **not** help in Verilator. The waveform showed the old data being resent, which proved the queue still grew. The final fix clears the queues explicitly, which works in every tool.
   *Lesson:* verify a fix with evidence, not with belief.
3. **Formal "bug" that was a harness bug.** The data-integrity BMC failed at cycle 9. The trace showed a burst running past the end of the 32-byte formal memory and aliasing to word 0, and the harness did not model aliasing. The DUT was correct per spec. *Lesson:* every counterexample is a design bug, a checker bug or a missing assumption; the spec decides which.

4. **Questa bring-up, first run: `vopt-7061`.** The TB zero-fills the RAM through the hierarchy (`dut.u_ram.mem[i] = 0`), but the RAM array was written in an `always_ff`, and SystemVerilog forbids any other process from writing such a variable. Verilator accepted it; Questa did not. *Fix:* the RAM array uses a plain `always @(posedge clk)`, which is the usual style for memory models that testbenches preload or backdoor-access. *Lesson:* tools differ in how strictly they enforce the LRM, so run the strictest one (here Questa) early.

Plus one assertion bug: `WB_RD_CNT_STEP` accepted both "+1" and "clear" when both happened together. That meant debug-lab bug 09 could never be caught. `WB_CNT_CLR_PRIORITY` was added. *Lesson:* review assertions like code.

## 5. Debug lab

```bash
make bug_list            # 16 bugs: 12 RTL, 4 TB, easy -> hard
make bug BUG=04          # inject one (git apply of debug_lab/bugs/bug04.patch)
make smoke               # or the test named in the list
...debug...
make bug_revert
cat debug_lab/solutions/bug04.md   # only AFTER you have written your own answer
```

Write this down for every bug, the way you would in an interview:

```
Symptom      : first error line + time
Localisation : which block / signal / cycle
Root cause   : one sentence
Proof        : how you know (wave, directed test, formal)
Prevention   : the check that would have caught it earlier
```

Detection matrix, measured when the lab was built (Verilator smoke test, seed 3):

| Bug | Caught by smoke? | First check to fire |
|---|---|---|
| 01 wrap mask | yes | TB data compare |
| 02 RLAST early | yes | TB RLAST check |
| 03 lane 3 enable | yes | TB data compare |
| 04 BID live signal | yes | TB BID check |
| 05 RVALID dropped | yes | `AXI_R_STABLE` |
| 06 FIXED increments | yes | TB data compare |
| 07 FIFO overflow | yes | `WB_AR_COUNT_RANGE` (white box, at the overflow cycle) |
| 08 W0C instead of W1C | yes | TB CSR check |
| 09 clear priority | **no** - needs the clear+increment corner (`WB_CNT_CLR_PRIORITY` + cover) | - |
| 10 DECERR→SLVERR | yes | `WB_BRESP_MATCHES_CAUSE` |
| 11 INCR step 4 | yes | TB data compare |
| 15 RVALID not reset | **no** in 2-state Verilator; Questa (4-state) shows X | - |
| 12, 13, 14, 16 (TB bugs) | need the UVM environment (Questa) | see solutions |

## 6. Habits that make you fast

- Make the **first** failure visible: `+UVM_MAX_QUIT_COUNT=1` stops at the first error.
- **Bisect in time**: rerun with the same seed and stop the sim earlier (`run 5000ns`).
- **Bisect in stimulus**: reduce `+KNOB_NUM_TXN` until it barely fails. The last burst is the culprit.
- **Bisect in code**: `git bisect run make smoke` finds the commit that broke it.
- **Two checkers disagree?** Believe neither: re-read the spec.
- Keep a personal **bug journal**. After 20 bugs you will recognise most new ones on sight.
