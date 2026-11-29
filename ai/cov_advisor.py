#!/usr/bin/env python3
"""
cov_advisor.py - turn coverage HOLES into concrete next actions

Input : functional coverage report text from Questa
            vcover report -details -cvg merged.ucdb -output cov_functional.txt
        (scripts/regress.py --cov writes it for you)
Output: * the list of uncovered bins, grouped by covergroup / coverpoint
        * knob overrides (+KNOB_...=N plusargs) predicted to hit them, from
          the team's rule table ai/cov_knob_map.json
        * directed tests to add to the next regression
        * (--llm) suggested NEW constraints / sequences for holes no rule covers

Usage
  python3 ai/cov_advisor.py regress_out/latest/cov_functional.txt
  python3 ai/cov_advisor.py ai/examples/cov_functional_sample.txt --json knobs.json
  python3 ai/cov_advisor.py cov_functional.txt --llm
"""
import argparse
import fnmatch
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

GROUP_RX = re.compile(r"^\s*(TYPE|Covergroup instance|INSTANCE)\s+(\S+)")
POINT_RX = re.compile(r"^\s*(Coverpoint|Cross)\s+(\S+)")
BIN_RX = re.compile(r"^\s*(bin|ignore_bin|illegal_bin|default bin)\s+(.+?)\s+(\d+)\s+(\d+)\s+(?:-\s+)?(ZERO|Covered|Uncovered|Occurred)\b")


def parse_holes(text):
    """Return list of 'cg/cp/bin' strings for bins with 0 hits (status ZERO)."""
    holes, cg, cp = [], "?", "?"
    for line in text.splitlines():
        line = line.lstrip("# ")
        m = GROUP_RX.match(line)
        if m:
            cg = m.group(2).rstrip("/").split("/")[-1].split("::")[-1]
            cp = "?"
            continue
        m = POINT_RX.match(line)
        if m:
            cp = m.group(2).split("/")[-1].split("::")[-1]
            continue
        m = BIN_RX.match(line)
        if m and m.group(1) == "bin" and m.group(5) == "ZERO":
            holes.append(f"{cg}/{cp}/{m.group(2).strip()}")
    # one entry per hole even if per_instance + type both list it
    seen, out = set(), []
    for h in holes:
        if h not in seen:
            seen.add(h)
            out.append(h)
    return out


def clip(name, val, limits):
    for pat, (lo, hi) in limits.items():
        if fnmatch.fnmatch(name, pat):
            val = max(lo, min(hi, val))
    return val


def advise(holes, rules_cfg, current=None):
    knobs = dict(rules_cfg["defaults"])
    knobs.update(current or {})
    changed, tests, unmatched, applied = {}, [], [], set()
    for h in holes:
        hit = False
        for idx, r in enumerate(rules_cfg["rules"]):
            if re.search(r["match"], h):
                hit = True
                if idx in applied:          # each rule fires at most once per iteration
                    break
                applied.add(idx)
                for k, f in r.get("mul", {}).items():
                    knobs[k] = clip(k, max(1, int(round(knobs.get(k, 1) * f))), rules_cfg["limits"])
                    changed[k] = knobs[k]
                for k, a in r.get("add", {}).items():
                    knobs[k] = clip(k, knobs.get(k, 0) + a, rules_cfg["limits"])
                    changed[k] = knobs[k]
                if r.get("test") and r["test"] not in tests:
                    tests.append(r["test"])
                break                       # first matching rule wins (order = priority)
        if not hit:
            unmatched.append(h)
    return knobs, changed, tests, unmatched


def plusargs(knobs_changed):
    return " ".join(f"+KNOB_{k}={v}" for k, v in sorted(knobs_changed.items()))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("report", help="vcover report -details -cvg output")
    ap.add_argument("--rules", default=os.path.join(HERE, "cov_knob_map.json"))
    ap.add_argument("--current", help="JSON of the knob values used in the last run")
    ap.add_argument("--json", help="write {holes, knobs, changed, plusargs, tests} here")
    ap.add_argument("--llm", action="store_true")
    args = ap.parse_args()

    holes = parse_holes(open(args.report, errors="replace").read())
    rules = json.load(open(args.rules))
    current = json.load(open(args.current)) if args.current else None
    knobs, changed, tests, unmatched = advise(holes, rules, current)

    print(f"{len(holes)} uncovered bin(s)")
    for h in holes:
        print("   ZERO ", h)
    if changed:
        print("\nKnob changes for the next iteration:\n   " + plusargs(changed))
    if tests:
        print("\nDirected tests that target these holes:\n   " + ", ".join(tests))
    if unmatched:
        print("\nNo rule for (needs an engineer, or --llm):")
        for h in unmatched:
            print("   ?    ", h)
    if args.json:
        json.dump({"holes": holes, "knobs": knobs, "changed": changed, "plusargs": plusargs(changed),
                   "tests": tests, "unmatched": unmatched}, open(args.json, "w"), indent=2)

    if args.llm and unmatched:
        sys.path.insert(0, HERE)
        from llm import ask
        root = os.path.dirname(HERE)
        item = open(os.path.join(root, "tb/uvm/agent/axi4_seq_item.svh")).read()
        cov = open(os.path.join(root, "tb/uvm/env/axi4_coverage.svh")).read()
        prompt = ("These functional coverage bins of an AXI4 memory slave UVM testbench are still at 0 hits "
                  "after a full regression:\n" + "\n".join(unmatched) +
                  "\n\nFor each hole: (1) explain why random stimulus may not reach it, (2) propose either a "
                  "constraint change in the sequence item or a short directed UVM sequence (SystemVerilog code), "
                  "(3) say if the bin might be unreachable by design and should be waived instead.\n\n"
                  f"## Sequence item\n```systemverilog\n{item}\n```\n\n## Coverage model\n```systemverilog\n{cov}\n```\n")
        ans = ask(prompt, offline_path="cov_advisor_prompt.txt")
        if ans:
            open("cov_advisor_llm.md", "w").write(ans + "\n")
            print("\nLLM suggestions written to cov_advisor_llm.md (review before using)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
