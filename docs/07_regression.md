# 07 - Regression

> Phase 7. A regression is the "is everything still good?" machine: many tests × many seeds, an automatic verdict for each, merged coverage, and a short list of what to look at.

## 1. Suites (`regression/regress_list.json`)

| Suite | Runs | Use |
|---|---|---|
| `smoke` | 5 | before every commit (minutes) |
| `nightly` | ~60 | every night; the sign-off gate (3 clean runs in a row) |
| `full` | ~100 | before a release; includes `axi4_stress_test` and 1000-burst random |
| `cdg` | 12 | used by `ai/cdg_loop.py` |

Seeds are random per run. They are printed, stored in `results.json` and reproducible with `--seed-base`. **A failure that you cannot reproduce from its seed is a testbench bug**: some randomness is not controlled by the seed (for example `$urandom` in a module, or wall-clock time).

## 2. Running

```bash
make regress SUITE=smoke                     # = python3 scripts/regress.py --suite smoke
make regress SUITE=nightly JOBS=16 COV=1
python3 scripts/regress.py --suite nightly --dry-run       # see the vsim commands
python3 scripts/regress.py --rerun-failed regress_out/latest/results.json   # rerun failures with VCD + UVM_HIGH
```

Output goes to `regress_out/<timestamp>/`, and `regress_out/latest` points to the newest one:

```
summary.txt      table + pass rate + exact rerun command per failure
report.html      the same, clickable
results.json     machine-readable -> ai/triage.py
<test>__<seed>/  sim.log, cov.ucdb, vsim.wlf
merged.ucdb, cov_summary.txt, cov_functional.txt, cov_assert.txt, cov_html/
```

## 3. Verdict rules (`classify()` in `scripts/regress.py`)

| Verdict | Condition |
|---|---|
| FAIL | `** TEST FAILED **`, any `UVM_ERROR`/`UVM_FATAL` message, **or any `** Error`/`** Fatal` line** |
| PASS | `** TEST PASSED **` and none of the above |
| TIMEOUT | wall-clock limit hit (the run is probably hung) |
| CRASH | no verdict line at all (compile or elaboration error, segfault, early `$finish`) |

> SVA `$error` messages are **not** counted by the UVM report server. A test can print "TEST PASSED" while an assertion fired. That is why the regression also scans for `** Error`. (The runner was tested with a fake simulator that produced exactly this case.)

## 4. Debugging a regression: the procedure

1. **Read `summary.txt` top-down.** Is the pass rate dropping everywhere (a broken build or common code), or in one test (a feature)?
2. **Cluster**: `python3 ai/triage.py regress_out/latest/results.json`. Twenty failures with one signature are one bug, not twenty.
3. Per cluster, **pick the best reproducer**: the run with the earliest error time. Shorter logs and waves mean faster debug.
4. **Rerun it with visibility**: the `make sim ... WAVES=1 VERB=UVM_HIGH` line is printed for you.
5. **Debug it** (docs/08). Then decide: DUT bug, TB bug or spec ambiguity. File it.
6. **After the fix: rerun the same seeds** (`--rerun-failed`), then a fresh nightly. A fix is proven only when the original seeds pass *and* new seeds pass.
7. Keep a **known-failures list** while a bug is open, so new failures stand out. `triage.md` from the previous run is enough.

## 5. Trend tracking

Keep `results.json` from every nightly run. The pass rate and coverage per night answer the two management questions: *"are we converging?"* and *"what is left?"* `ai/cdg_loop.py` writes `cdg_history.json` in the same spirit.

## 6. CI (`.github/workflows/ci.yml`)

GitHub-hosted runners have no Questa license, so CI runs the license-free gates on every push:

- Verilator lint and the smoke test with all SVA, on 3 seeds
- slang full elaboration of the UVM testbench (catches syntax and type errors before you spend a license)
- the AI tooling self-tests and a dry run of the regression runner

Formal is not in CI: SymbiYosys is not packaged for the Ubuntu runner. Add the
`YosysHQ/setup-oss-cad-suite` action if you want it there.

The Questa nightly runs on your own machine or farm (`make regress SUITE=nightly COV=1`).
