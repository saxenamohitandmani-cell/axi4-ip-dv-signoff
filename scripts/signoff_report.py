#!/usr/bin/env python3
"""
signoff_report.py - collect the evidence for verification sign-off into one
markdown report (signoff/SIGNOFF_REPORT.md).

Inputs (whatever exists is used; missing items are reported as MISSING):
  regress_out/<run>/results.json      regression verdicts       (--results, repeatable)
  regress_out/<run>/cov_summary.txt   vcover report -summary
  regress_out/<run>/cov_functional.txt  for remaining holes
  signoff/waivers.json                reviewed waivers
  vplan/vplan.csv                     the plan

  python3 scripts/signoff_report.py --results regress_out/latest/results.json
"""
import argparse
import csv
import datetime
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "ai"))
import cov_advisor  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--results", action="append", default=[], help="results.json of a nightly run (give the last 3)")
    ap.add_argument("--waivers", default=os.path.join(ROOT, "signoff", "waivers.json"))
    ap.add_argument("--out", default=os.path.join(ROOT, "signoff", "SIGNOFF_REPORT.md"))
    args = ap.parse_args()
    if not args.results and os.path.exists(os.path.join(ROOT, "regress_out", "latest", "results.json")):
        args.results = [os.path.join(ROOT, "regress_out", "latest", "results.json")]

    md = [f"# Verification sign-off report - axi4_mem_slave", "",
          f"Generated {datetime.datetime.now():%Y-%m-%d %H:%M}. Criteria: docs/10_signoff.md", ""]
    verdict = []

    md += ["## 1. Regression", "", "| Run | Suite | Runs | Pass rate |", "|---|---|---|---|"]
    for r in args.results:
        d = json.load(open(r))
        md.append(f"| {d['started']} | {d['suite']} | {len(d['runs'])} | {d['pass_rate']:.1f}% |")
        verdict.append(("regression " + d["started"], d["pass_rate"] == 100.0))
    if not args.results:
        md.append("| MISSING | | | |")
        verdict.append(("regression results", False))

    md += ["", "## 2. Coverage", ""]
    waivers = json.load(open(args.waivers)).get("waivers", []) if os.path.exists(args.waivers) else []
    for r in args.results[-1:]:
        base = os.path.dirname(r)
        summ = os.path.join(base, "cov_summary.txt")
        func = os.path.join(base, "cov_functional.txt")
        if os.path.exists(summ):
            md += ["```", open(summ).read().strip()[:4000], "```"]
        else:
            md.append("cov_summary.txt MISSING (run the regression with --cov)")
        if os.path.exists(func):
            holes = cov_advisor.parse_holes(open(func, errors="replace").read())
            open_holes = [h for h in holes if not any(re.search(w["match"], h) for w in waivers)]
            md += ["", f"Functional holes: {len(holes)}, waived: {len(holes) - len(open_holes)}, "
                       f"**open: {len(open_holes)}**", ""]
            md += [f"- `{h}`" for h in open_holes]
            verdict.append(("functional coverage closed (after waivers)", not open_holes))
        else:
            verdict.append(("functional coverage report", False))

    md += ["", "## 3. Waivers", "", "| Match | Reason | Reviewer |", "|---|---|---|"]
    md += [f"| `{w['match']}` | {w['reason']} | {w.get('reviewer', '')} |" for w in waivers] or ["| none | | |"]

    md += ["", "## 4. Verification plan", ""]
    rows = list(csv.DictReader(open(os.path.join(ROOT, "vplan", "vplan.csv"))))
    p1 = [r for r in rows if r["priority"] == "P1"]
    md.append(f"{len(rows)} rows, {len(p1)} P1. Every row names its check and its coverage item "
              "(vplan/vplan.csv). Status per row is taken from sections 1-2.")

    md += ["", "## 5. Verdict", "", "| Criterion | Met |", "|---|---|"]
    md += [f"| {k} | {'YES' if ok else '**NO**'} |" for k, ok in verdict]
    md += ["", "Manual items (tick in signoff/signoff_checklist.md): formal results, lint, "
               "assertion fire-test (debug lab), open bug list, spec/plan review."]
    os.makedirs(os.path.dirname(args.out), exist_ok=True)
    open(args.out, "w").write("\n".join(md) + "\n")
    print(f"written {args.out}  ({sum(ok for _, ok in verdict)}/{len(verdict)} automatic criteria met)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
