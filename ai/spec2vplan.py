#!/usr/bin/env python3
"""
spec2vplan.py - LLM-assisted drafting of verification-plan rows and SVA

Feeds the spec (docs/01_spec.md) and the CURRENT plan (vplan/vplan.csv) to
Claude and asks for:
  1. features in the spec that the plan does not cover yet (gap analysis)
  2. new plan rows in the same CSV format
  3. candidate SVA properties for the new rows

Output goes to ai/out/ as DRAFTS. An engineer reviews every row before it is
copied into vplan/vplan.csv - the LLM is a fast junior, not the sign-off owner.
Typical review findings: properties that are vacuous, rows that restate the
spec without saying how it is checked, invented signal names.

Usage
  python3 ai/spec2vplan.py                      # needs the anthropic SDK + credentials
  python3 ai/spec2vplan.py --offline            # just write the prompt to ai/out/
"""
import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

SYSTEM = ("You are a principal ASIC design-verification engineer reviewing a verification plan. "
          "You only use signal and register names that appear in the material you are given.")

TASK = """Below are (A) the specification of an AXI4 memory slave IP and (B) its current verification plan (CSV).

1. GAP ANALYSIS: list every behaviour in the spec that no plan row covers, citing the spec section.
2. NEW ROWS: for each gap, write a CSV row in exactly the plan's column format. The 'check' column must say
   HOW it is checked (scoreboard / assertion name / directed test), and 'coverage' must name a covergroup/bin
   or a cover property.
3. SVA: for each new row that is best checked by an assertion, write a concurrent SVA property using only the
   port names of the protocol checker (awvalid, awready, ..., rlast) or the white-box names in the spec.
   Mark each property PROTOCOL or DUT-SPECIFIC.

Answer with three markdown sections: '## Gaps', '## New rows' (one ```csv block), '## SVA' (one ```systemverilog block).
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--spec", default=os.path.join(ROOT, "docs", "01_spec.md"))
    ap.add_argument("--vplan", default=os.path.join(ROOT, "vplan", "vplan.csv"))
    ap.add_argument("--outdir", default=os.path.join(HERE, "out"))
    ap.add_argument("--offline", action="store_true")
    args = ap.parse_args()

    os.makedirs(args.outdir, exist_ok=True)
    prompt = (TASK + "\n## (A) Specification\n" + open(args.spec).read() +
              "\n\n## (B) Current verification plan\n```csv\n" + open(args.vplan).read() + "\n```\n")
    prompt_file = os.path.join(args.outdir, "spec2vplan_prompt.txt")
    if args.offline:
        open(prompt_file, "w").write("# SYSTEM\n" + SYSTEM + "\n\n# USER\n" + prompt)
        print(f"prompt written to {prompt_file}")
        return 0
    from llm import ask
    ans = ask(prompt, system=SYSTEM, offline_path=prompt_file)
    if ans:
        out = os.path.join(args.outdir, "vplan_draft.md")
        open(out, "w").write("<!-- LLM DRAFT - review every row before using it -->\n" + ans + "\n")
        print(f"draft written to {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
