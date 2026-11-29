#!/usr/bin/env python3
"""
cdg_loop.py - closed-loop COVERAGE-DIRECTED GENERATION

  regress (with knobs) -> merge coverage -> find holes -> adjust knobs -> repeat

This is the classic "AI/ML for verification" loop in its simplest honest form:
a feedback controller over the stimulus knobs. The policy here is the rule
table (ai/cov_knob_map.json); you can swap in smarter policies - e.g. a bandit
that learns which knob change closed which hole, or an LLM proposing new
constraints (--llm) - without changing the loop.

Usage
  python3 ai/cdg_loop.py --suite cdg --iters 5 --jobs 8
  python3 ai/cdg_loop.py --suite cdg --iters 3 --dry-run   # show what would run

Writes regress_out/cdg_history.json and prints the hole count per iteration.
Stop criteria: no holes left, holes stopped decreasing for 2 iterations, or --iters.
"""
import argparse
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import cov_advisor  # noqa: E402


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--suite", default="cdg")
    ap.add_argument("--iters", type=int, default=5)
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--out", default=os.path.join(ROOT, "regress_out"))
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    rules = json.load(open(os.path.join(HERE, "cov_knob_map.json")))
    knobs = dict(rules["defaults"])
    changed = {}
    history, stall = [], 0
    for it in range(1, args.iters + 1):
        plus = cov_advisor.plusargs(changed)
        cmd = [sys.executable, os.path.join(ROOT, "scripts", "regress.py"), "--suite", args.suite,
               "--cov", "--jobs", str(args.jobs), "--out", args.out, "--plusargs", plus]
        if it > 1:
            cmd.append("--no-compile")
        if args.dry_run:
            cmd.append("--dry-run")
        print(f"\n=== CDG iteration {it}: {plus or '(default knobs)'}")
        subprocess.run(cmd)
        report = os.path.join(args.out, "latest", "cov_functional.txt")
        if args.dry_run or not os.path.exists(report):
            print("no coverage report (dry run or no license) - stopping")
            break
        holes = cov_advisor.parse_holes(open(report, errors="replace").read())
        knobs, changed, tests, unmatched = cov_advisor.advise(holes, rules, knobs)
        history.append({"iter": it, "plusargs": plus, "holes": len(holes), "hole_list": holes,
                        "suggested_tests": tests, "unmatched": unmatched})
        print(f"iteration {it}: {len(holes)} hole(s); next knobs: {cov_advisor.plusargs(changed)}")
        if not holes:
            print("coverage closed")
            break
        if len(history) > 1 and len(holes) >= history[-2]["holes"]:
            stall += 1
            if stall >= 2:
                print("holes no longer decreasing - remaining holes need directed tests, "
                      "new constraints, or a waiver review")
                break
        else:
            stall = 0
        if not changed:
            print("no rule can move the remaining holes - stopping")
            break

    os.makedirs(args.out, exist_ok=True)
    json.dump(history, open(os.path.join(args.out, "cdg_history.json"), "w"), indent=2)
    for h in history:
        print(f"  iter {h['iter']}: {h['holes']:>4} holes   {h['plusargs']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
