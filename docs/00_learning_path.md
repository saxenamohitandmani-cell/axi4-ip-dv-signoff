# 00 - Learning Path

How to work through this repository so that, at the end, you can explain and defend every line, and debug the next DV problem you meet. Budget roughly 6-8 weeks at 1-2 hours a day.

| Week | Phase | Read | Do (hands-on) | You can now answer |
|---|---|---|---|---|
| 1 | Spec + plan | docs/01, docs/02, `vplan.csv` | Draw every burst example of §3.3 by hand; write 3 missing plan rows | "How does a WRAP address sequence work?" "Why is WLAST not used?" |
| 1 | RTL | docs/03, all of `rtl/` | `make lint`, `make synth`, `make smoke WAVES=1`; read the VCD | "Explain your pipeline register with back-pressure." |
| 2 | Assertions | docs/04 §1-3, `sva/` | Break the RTL by hand (any line); predict which assertion fires; check | "Black-box vs white-box assertions?" "What is a vacuous pass?" |
| 2 | Formal | docs/04 §4-6, `formal/` | Run both .sby files on Tabby; inject bug 07 and read the counterexample | "What is a symbolic address?" "assume vs assert?" |
| 3 | UVM bring-up | docs/05 | **First Questa run**: `make sim TEST=axi4_smoke_test`. Fix whatever breaks and log each fix (that is real bring-up experience) | "Why a pipelined driver?" "How does your scoreboard handle R/W hazards?" |
| 4 | Coverage | docs/06 | `make regress SUITE=nightly COV=1`; read the HTML; close 3 holes by hand, then with `cdg_loop.py` | "How do you know you are done?" |
| 5 | Regression + debug | docs/07, docs/08 | Debug lab: all 16 bugs, the journal template for each, *before* reading the solutions | "Walk me through how you debugged a failure." |
| 6 | AI | docs/09 | `triage.py` on a real failing regression; `spec2vplan.py`; compare the LLM output with your own analysis | "Where does AI help in DV, and where does it not?" |
| 7 | Sign-off | docs/10 | Fill in the checklist with real evidence; write `SIGNOFF_REPORT.md` | "What would you need to sign this IP off?" |

## Rules that make this *your* project

1. **Run everything yourself.** Every result in the README you have to re-create on your own machine before you claim it.
2. **Change something in every phase**: one new assertion, one new sequence, one new covergroup bin, one exercise from the end of each doc. Commit them under your name.
3. **Keep a bug journal** (template in docs/08). The 16 lab bugs plus whatever you hit during Questa bring-up: that list is your interview material.
4. **Be honest about the origin.** This was AI-assisted scaffolding, and you then brought it up, debugged it, extended it and signed it off. Senior interviewers respect that; they do not respect a project the candidate cannot explain.

## Interview questions this project prepares you for

- AXI: the five channels, why READY must not depend on VALID, burst types, the 4 KB rule, narrow and unaligned transfers, ordering per ID, what EXOKAY means.
- UVM: get() vs get_next_item(), response handlers, clocking blocks, analysis ports, `uvm_analysis_imp_decl`, the factory, config_db, the RAL predictor and its explicit vs. auto prediction, `uvm_reg_bit_bash_seq` exclusions.
- SVA: `|->` vs `|=>`, `$stable`, `disable iff`, covers, bind, vacuity.
- Formal: BMC vs induction vs PDR, assumptions and over-constraint, symbolic variables, vacuity checks.
- Methodology: verification plans, coverage closure, waivers, regressions, triage, sign-off criteria.
