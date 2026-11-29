# 06 - Coverage

> Phase 6. Checks say *"if it happened, it was right"*. Coverage says *"it happened"*. You need both.

## 1. Functional coverage model (`tb/uvm/env/axi4_coverage.svh`)

| Covergroup | Samples | Key items | Plan rows |
|---|---|---|---|
| `cg_legal` | each OKAY memory burst | burst × size × dir, burst × len (illegal crosses ignored), IDs | VP-BURST-*, VP-SIZE-01, VP-ID-01 |
| `cg_addr` | each OKAY memory burst | unaligned INCR, byte offset, wrap start position, ends at 4 KB, memory edges | VP-ADDR-* |
| `cg_err` | every burst | dir × error cause (WR_PROTECT ignored for reads) | VP-ERR-* |
| `cg_strb` | every write beat | none / single byte / half / full / sparse × size | VP-STRB-01 |
| `cg_timing` | every burst | address wait, response stall, outstanding depth, W before AW, R/W overlap | VP-HS-*, VP-ORD-03 |
| `cg_csr` | OKAY CSR accesses | register × dir, CTRL write values, STATUS W1C patterns | VP-CSR-* |
| `cg_hazard` (scoreboard) | every checked byte | exact vs. old-or-new read | VP-DATA-02 |

Plus SVA cover properties (`COV_*`, `WB_COV_*`) for cycle-level scenarios: FIFO full, push into a full FIFO, clear during increment, same-word R/W.

### Design rules used
- **Sample only what is legal and meaningful.** `cg_legal` samples OKAY memory bursts only. Errors go to `cg_err`, so an error burst cannot "cover" a legal bin.
- **`ignore_bins` for crosses that cannot exist** (WRAP × 3 beats). An illegal combination is a checker's job, not a coverage hole.
- **Bins come from the spec**, not from the implementation: `len256` exists because the spec says 256 is the maximum.

## 2. Code coverage

`make compile COV=1` builds with `+cover=bcefst+/tb_top/dut` (branch, condition, expression, FSM, statement, toggle), restricted to the DUT. `scripts/regress.py --cov` merges the UCDBs and writes `cov_summary.txt` and `cov_html/`.

Typical holes, and what to do about them:

| Hole | Action |
|---|---|
| `default:` branch of a fully-decoded case | exclude (unreachable), with a comment in `signoff/cov_exclusions.do` |
| toggle of `awaddr[31:17]` | real hole: random never uses high addresses → add an `err_seq` address, or waive |
| FSM transition `W_RESP → W_RESP` with `!b_ready` | real hole if back-pressure is never applied → use `axi4_backpressure_test` |

## 3. Closure loop

```
run regression with coverage  ->  vcover merge  ->  find holes
      ^                                                 |
      |                     cov_advisor.py: rule table maps hole -> knob change / directed test
      +-------------- cdg_loop.py applies knobs and reruns ---------+
                     (anything left: new directed test or reviewed waiver)
```

```bash
make regress SUITE=nightly COV=1
python3 ai/cov_advisor.py regress_out/latest/cov_functional.txt
python3 ai/cdg_loop.py --suite cdg --iters 5
```

## 4. Questa coverage commands (cheat sheet)

```bash
vcover merge -out merged.ucdb run*/cov.ucdb
vcover report -summary merged.ucdb
vcover report -details -cvg merged.ucdb            # covergroups, bin by bin
vcover report -details -assert -directive merged.ucdb   # assertions + covers
vcover report -html -output cov_html merged.ucdb
vcover ranktest -rankfile rank.txt run*/cov.ucdb   # which tests contribute coverage
```

In the GUI: `coverage open merged.ucdb`, then the "Covergroups" and "Assertions" windows. `coverage exclude -du axi4_mem_wr_ctrl -linerange 120` writes exclusions.
