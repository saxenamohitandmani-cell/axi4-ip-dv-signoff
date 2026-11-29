# Sign-off checklist - axi4_mem_slave

Tick every line with evidence (file / run / link). Unticked = not signed off.

## Specification & plan
- [ ] Spec reviewed by designer + verifier (docs/01_spec.md, version/date)
- [ ] Every spec section maps to >= 1 vplan row (`python3 ai/spec2vplan.py` gap list reviewed)
- [ ] Every vplan row names its check AND its coverage item

## RTL quality
- [ ] `make lint` clean; every waiver in rtl/lint_waivers.vlt has a reason
- [ ] `make synth` clean, no latches, flop count reviewed
- [ ] CDC: single clock domain - N/A (documented)

## Simulation
- [ ] `nightly` 100% pass on 3 consecutive runs with fresh seeds (results.json x3)
- [ ] `full` 100% pass once
- [ ] No UVM_WARNING left that nobody understands
- [ ] Smoke suite also run on a 4-state simulator (Questa) - X/reset bugs

## Coverage
- [ ] Functional coverage 100% after waivers (`scripts/signoff_report.py`)
- [ ] Code coverage: statement/branch/FSM 100%, toggle >= 95% after exclusions (signoff/cov_exclusions.do)
- [ ] All SVA cover properties hit (cov_assert.txt)
- [ ] Waivers reviewed (signoff/waivers.json)

## Assertions & formal
- [ ] Every assertion fired at least once in a mutation run (debug lab detection matrix, docs/08)
- [ ] Protocol properties: BMC >= 20 cycles clean and/or unbounded proof
- [ ] Data integrity: BMC >= 10 cycles clean (FV_DATA)
- [ ] Formal covers reachable (no vacuous proofs)

## Bugs
- [ ] No open severity-1/2 bugs; open severity-3 bugs listed with owner
- [ ] Every fixed bug has a regression test or assertion that catches it

## Sign-off
| Role | Name | Date |
|---|---|---|
| DV owner | | |
| Design owner | | |
| Lead | | |
