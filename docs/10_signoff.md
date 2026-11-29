# 10 - Sign-off

> Phase 10. Sign-off is a claim backed by evidence: *"we have checked everything the spec requires, we can show that every scenario happened, and nothing is failing."* The checklist is [`signoff/signoff_checklist.md`](../signoff/signoff_checklist.md).

## 1. Criteria

| Area | Criterion | Evidence |
|---|---|---|
| Plan | every spec section → plan row → check + coverage | `vplan/vplan.csv`, spec2vplan gap review |
| Regression | `nightly` 100% × 3 consecutive runs, fresh seeds; `full` 100% once | `results.json` |
| Functional coverage | 100% after reviewed waivers | `signoff_report.py`, `waivers.json` |
| Code coverage | stmt/branch/FSM 100%, toggle ≥ 95% after exclusions | `cov_summary.txt`, `cov_exclusions.do` |
| Assertions | each one fired in a mutation run; every cover hit | debug-lab matrix (docs/08), `cov_assert.txt` |
| Formal | protocol BMC ≥ 20 + proof; data BMC ≥ 10; covers reachable | SBY logs |
| Static | lint clean (waivers justified), synthesis clean | `make lint`, `make synth` |
| Bugs | no open sev-1/2; every fixed bug has a test/assertion | bug tracker |

## 2. Producing the report

```bash
make regress SUITE=nightly COV=1        # x3 on different days/seeds
make regress SUITE=full COV=1
python3 scripts/signoff_report.py \
    --results regress_out/<night1>/results.json \
    --results regress_out/<night2>/results.json \
    --results regress_out/<night3>/results.json
# -> signoff/SIGNOFF_REPORT.md   (automatic criteria + list of open holes)
```

## 3. Waivers: the honest part of sign-off

A waiver says: *"this bin/line is not covered, and that is acceptable, because ..."*. Good reasons are "unreachable by construction, and here is the assertion that proves it", or "configuration not used in this product". Bad reasons are "hard to hit" and "ran out of time": those are open items, not waivers.

The example in `signoff/waivers.json` (`cp_outstanding.over`) is a real one: with `OUTSTANDING=4` the bin cannot be reached. It is reviewed again whenever the parameter changes.

## 4. What this repository has demonstrated, and what is left for you

See the status table in the README. In short: the RTL, assertions, formal (protocol proven unbounded), smoke regression, regression and triage infrastructure and debug lab are all exercised. **The UVM environment has been compile-checked but not simulated.** Running `nightly` on Questa, closing coverage and filling in this checklist is your part. That is exactly the experience you will describe in an interview.
