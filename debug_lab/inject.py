#!/usr/bin/env python3
"""
inject.py - debug lab: inject ONE known bug into the RTL or testbench

  python3 debug_lab/inject.py list
  python3 debug_lab/inject.py apply 03        (or: make bug BUG=03)
  python3 debug_lab/inject.py status
  python3 debug_lab/inject.py revert          (or: make bug_revert)

Rules of the lab (docs/08_debug_methodology.md):
  1. Apply a bug, run the suggested test/regression, DEBUG IT FROM THE LOGS
     AND WAVES. Do not open the patch file - that is the answer.
  2. Write down: symptom -> first failing check -> hypothesis -> proof -> fix.
  3. Only then compare with debug_lab/solutions/bugNN.md.
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
STATE = os.path.join(HERE, ".active_bug")
CATALOG = os.path.join(HERE, "catalog.json")


def run_patch(patch, reverse=False):
    cmd = ["git", "apply"] + (["-R"] if reverse else []) + [patch]
    r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    if r.returncode != 0:  # not a git checkout? fall back to patch(1)
        cmd = ["patch", "-p1"] + (["-R"] if reverse else []) + ["-i", patch]
        r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"could not {'revert' if reverse else 'apply'} {patch}:\n{r.stdout}{r.stderr}")


def main():
    cat = json.load(open(CATALOG))
    cmd = sys.argv[1] if len(sys.argv) > 1 else "list"
    active = open(STATE).read().strip() if os.path.exists(STATE) else None

    if cmd == "list":
        print(f"{'ID':<4} {'AREA':<5} {'LEVEL':<7} {'RUN THIS':<34} SYMPTOM HINT")
        for b in cat["bugs"]:
            print(f"{b['id']:<4} {b['area']:<5} {b['level']:<7} {b['run']:<34} {b['hint']}")
        if active:
            print(f"\nactive bug: {active}")
    elif cmd == "status":
        print(f"active bug: {active}" if active else "no bug injected")
    elif cmd == "apply":
        if len(sys.argv) < 3:
            sys.exit("usage: inject.py apply NN")
        if active:
            sys.exit(f"bug {active} is still active - run 'inject.py revert' first")
        bid = sys.argv[2].zfill(2)
        patch = os.path.join(HERE, "bugs", f"bug{bid}.patch")
        if not os.path.exists(patch):
            sys.exit(f"no such bug {bid}")
        run_patch(patch)
        open(STATE, "w").write(bid)
        b = next(x for x in cat["bugs"] if x["id"] == bid)
        print(f"bug {bid} injected ({b['area']}, {b['level']}).\n  run : {b['run']}\n  hint: {b['hint']}\n"
              "Debug it, then 'make bug_revert'. The answer is in debug_lab/solutions/ - no peeking.")
    elif cmd == "revert":
        if not active:
            print("no bug injected")
            return 0
        run_patch(os.path.join(HERE, "bugs", f"bug{active}.patch"), reverse=True)
        os.remove(STATE)
        print(f"bug {active} reverted")
    else:
        sys.exit(__doc__)
    return 0


if __name__ == "__main__":
    sys.exit(main())
