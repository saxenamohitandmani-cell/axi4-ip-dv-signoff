#!/usr/bin/env python3
"""
regress.py - parallel regression runner for Questa (stdlib only, Python 3.6+)

  python3 scripts/regress.py --suite smoke
  python3 scripts/regress.py --suite nightly --jobs 8 --cov
  python3 scripts/regress.py --suite nightly --dry-run          # print commands only
  python3 scripts/regress.py --rerun-failed regress_out/latest/results.json

What it does
  1. compiles once           (make compile [COV=1])
  2. runs every (test, seed) of the suite in parallel, each in its own dir
  3. classifies each run     PASS / FAIL / TIMEOUT / CRASH  (see classify())
  4. merges coverage         (vcover merge + text and HTML reports)
  5. writes results.json, summary.txt, report.html, and a rerun command for
     every failure          ->  feed results.json to ai/triage.py

IMPORTANT: a run is a FAIL if the log has "** Error" even when UVM says
"TEST PASSED" - SVA $error messages are NOT counted by the UVM report server.
"""
import argparse
import concurrent.futures as cf
import datetime
import html
import json
import os
import random
import re
import shlex
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

FAIL_RX = re.compile(r"\*\* TEST FAILED \*\*|^# \*\* (Error|Fatal)|^\*\* (Error|Fatal)|%Error|"
                     r"UVM_(ERROR|FATAL) (?!:)", re.M)
PASS_RX = re.compile(r"\*\* TEST PASSED \*\*")
SIMTIME_RX = re.compile(r"Time:\s*([0-9.]+)\s*(ns|ps|us)")


def classify(log_text, timed_out):
    if timed_out:
        return "TIMEOUT"
    if FAIL_RX.search(log_text):
        return "FAIL"
    if PASS_RX.search(log_text):
        return "PASS"
    return "CRASH"        # no verdict at all: elaboration error, segfault, $finish too early ...


def first_fail_line(log_text):
    m = FAIL_RX.search(log_text)
    if not m:
        return ""
    start = log_text.rfind("\n", 0, m.start()) + 1
    end = log_text.find("\n", m.end())
    return log_text[start:end if end > 0 else None].strip()[:300]


def load_list(path):
    with open(path) as f:
        return json.load(f)


def expand_suite(cfg, suite, seed_base):
    if suite not in cfg["suites"]:
        sys.exit(f"unknown suite '{suite}'. Known: {', '.join(cfg['suites'])}")
    rng = random.Random(seed_base)
    jobs = []
    for entry in cfg["suites"][suite]:
        if "include" in entry:                       # suites can include other suites
            jobs += expand_suite(cfg, entry["include"], rng.randrange(1 << 30))
            continue
        seeds = entry.get("seed_list") or [rng.randrange(1, 1 << 31) for _ in range(entry.get("seeds", 1))]
        for s in seeds:
            jobs.append({"test": entry["test"], "seed": s, "plusargs": entry.get("plusargs", ""),
                         "timeout_s": entry.get("timeout_s", cfg["defaults"]["timeout_s"])})
    return jobs


def build_cmd(cfg, job, rundir, args):
    t = cfg["simulator"]
    do = (t["do_cov"] if args.cov else t["do_nocov"]).format(rundir=rundir)
    return t["run"].format(
        top=t["top"], seed=job["seed"], test=job["test"], verb=args.verb,
        cov_flag=t["cov_flag"] if args.cov else "", rundir=rundir, do=do,
        plusargs=" ".join(filter(None, [cfg["defaults"].get("plusargs", ""), job["plusargs"], args.plusargs])))


def run_one(cfg, job, outdir, args):
    name = f"{job['test']}__{job['seed']}"
    rundir = os.path.join(outdir, name)
    os.makedirs(rundir, exist_ok=True)
    cmd = build_cmd(cfg, job, rundir, args)
    rec = dict(job, name=name, cmd=cmd, log=os.path.join(rundir, "sim.log"),
               rerun_cmd=f"make sim TEST={job['test']} SEED={job['seed']} WAVES=1 VERB=UVM_HIGH"
                         + (f" PLUSARGS='{job['plusargs']}'" if job["plusargs"] else ""))
    if args.dry_run:
        print(cmd)
        rec.update(status="DRYRUN", wall_s=0, first_fail="")
        return rec
    t0 = time.time()
    timed_out = False
    with open(os.path.join(rundir, "stdout.txt"), "w") as so:
        try:
            subprocess.run(cmd, shell=True, cwd=os.path.join(ROOT, cfg["simulator"]["cwd"]),
                           stdout=so, stderr=subprocess.STDOUT, timeout=job["timeout_s"])
        except subprocess.TimeoutExpired:
            timed_out = True
    try:
        text = open(rec["log"], errors="replace").read()
    except OSError:
        text = open(os.path.join(rundir, "stdout.txt"), errors="replace").read()
        rec["log"] = os.path.join(rundir, "stdout.txt")
    rec["status"] = classify(text, timed_out)
    rec["first_fail"] = first_fail_line(text)
    rec["wall_s"] = round(time.time() - t0, 1)
    m = SIMTIME_RX.findall(text)
    rec["sim_time"] = " ".join(m[-1]) if m else ""
    print(f"  {rec['status']:<8} {name:<45} {rec['wall_s']:>7}s  {rec['first_fail'][:80]}")
    return rec


def merge_coverage(cfg, outdir, runs):
    ucdbs = [os.path.join(outdir, r["name"], "cov.ucdb") for r in runs
             if os.path.exists(os.path.join(outdir, r["name"], "cov.ucdb"))]
    if not ucdbs:
        print("coverage: no UCDB files found")
        return
    lst = os.path.join(outdir, "ucdb_list.txt")
    with open(lst, "w") as f:
        f.write("\n".join(ucdbs) + "\n")
    merged = os.path.join(outdir, "merged.ucdb")
    for step in cfg["simulator"]["cov_merge"]:
        c = step.format(merged=merged, list=lst, outdir=outdir, ucdbs=" ".join(ucdbs))
        print("coverage:", c)
        subprocess.run(c, shell=True, cwd=outdir)


def write_reports(outdir, runs, args, t_start):
    n = len(runs)
    by = {}
    for r in runs:
        by.setdefault(r["status"], []).append(r)
    n_pass = len(by.get("PASS", []))
    with open(os.path.join(outdir, "results.json"), "w") as f:
        json.dump({"suite": args.suite, "started": t_start, "cov": args.cov,
                   "pass_rate": (100.0 * n_pass / n) if n else 0.0, "runs": runs}, f, indent=2)

    lines = [f"Regression '{args.suite}'  started {t_start}", "=" * 78,
             f"{'STATUS':<8} {'TEST':<34} {'SEED':>11} {'WALL(s)':>8}  FIRST FAILURE", "-" * 78]
    for r in sorted(runs, key=lambda r: (r["status"] == "PASS", r["test"])):
        lines.append(f"{r['status']:<8} {r['test']:<34} {r['seed']:>11} {r['wall_s']:>8}  {r['first_fail'][:60]}")
    lines += ["-" * 78, "  ".join(f"{k}={len(v)}" for k, v in sorted(by.items())),
              f"PASS RATE: {100.0 * n_pass / n if n else 0:.1f}% ({n_pass}/{n})", ""]
    fails = [r for r in runs if r["status"] not in ("PASS", "DRYRUN")]
    if fails:
        lines.append("Reproduce failures (with waves):")
        lines += [f"  {r['rerun_cmd']}" for r in fails]
        lines += ["", "Next step:  python3 ai/triage.py " + os.path.join(outdir, "results.json")]
    summary = "\n".join(lines)
    open(os.path.join(outdir, "summary.txt"), "w").write(summary + "\n")
    print("\n" + summary)

    rows = "".join(
        f"<tr class='{html.escape(r['status'])}'><td>{html.escape(r['status'])}</td><td>{html.escape(r['test'])}</td>"
        f"<td>{r['seed']}</td><td>{r['wall_s']}</td><td><code>{html.escape(r['first_fail'])}</code></td>"
        f"<td><a href='{html.escape(os.path.relpath(r['log'], outdir))}'>log</a></td></tr>"
        for r in sorted(runs, key=lambda r: (r["status"] == "PASS", r["test"])))
    page = f"""<!doctype html><meta charset="utf-8"><title>Regression {html.escape(args.suite)}</title>
<style>body{{font-family:sans-serif;margin:16px}} td,th{{padding:4px 8px;border-bottom:1px solid #ccc}}
.PASS td:first-child{{color:#0a0}} .FAIL td:first-child,.CRASH td:first-child,.TIMEOUT td:first-child{{color:#c00;font-weight:bold}}</style>
<h1>Regression {html.escape(args.suite)}</h1><p>{html.escape(t_start)} - pass rate
{100.0 * n_pass / n if n else 0:.1f}% ({n_pass}/{n})</p>
<table><tr><th>Status</th><th>Test</th><th>Seed</th><th>Wall s</th><th>First failure</th><th></th></tr>{rows}</table>"""
    open(os.path.join(outdir, "report.html"), "w").write(page)
    return 0 if not fails else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--list", default=os.path.join(ROOT, "regression", "regress_list.json"))
    ap.add_argument("--suite", default="smoke")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--cov", action="store_true", help="collect + merge coverage")
    ap.add_argument("--verb", default="UVM_LOW")
    ap.add_argument("--plusargs", default="", help="extra plusargs for every run (e.g. knob overrides)")
    ap.add_argument("--seed-base", type=int, default=None, help="make the seed list reproducible")
    ap.add_argument("--out", default=os.path.join(ROOT, "regress_out"))
    ap.add_argument("--no-compile", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--rerun-failed", metavar="RESULTS_JSON")
    args = ap.parse_args()

    cfg = load_list(args.list)
    t_start = datetime.datetime.now().strftime("%Y-%m-%d_%H%M%S")
    outdir = os.path.join(args.out, t_start)
    os.makedirs(outdir, exist_ok=True)
    latest = os.path.join(args.out, "latest")
    try:
        if os.path.islink(latest):
            os.remove(latest)
        os.symlink(t_start, latest)
    except OSError:
        pass

    if args.rerun_failed:
        prev = json.load(open(args.rerun_failed))
        jobs = [{"test": r["test"], "seed": r["seed"], "plusargs": (r.get("plusargs", "") + " +VCD").strip(),
                 "timeout_s": r.get("timeout_s", 1800)} for r in prev["runs"] if r["status"] != "PASS"]
        args.suite = "rerun_failed"
        args.verb = "UVM_HIGH"
    else:
        seed_base = args.seed_base if args.seed_base is not None else random.randrange(1 << 30)
        jobs = expand_suite(cfg, args.suite, seed_base)
        print(f"suite '{args.suite}': {len(jobs)} run(s), seed base {seed_base}, {args.jobs} parallel job(s)")

    if not args.no_compile and not args.dry_run:
        c = f"make -C {shlex.quote(ROOT)} compile COV={1 if args.cov else 0}"
        print("compile:", c)
        if subprocess.run(c, shell=True).returncode != 0:
            sys.exit("compile failed - fix it before running a regression")

    with cf.ThreadPoolExecutor(max_workers=max(1, args.jobs)) as ex:
        runs = list(ex.map(lambda j: run_one(cfg, j, outdir, args), jobs))

    if args.cov and not args.dry_run:
        merge_coverage(cfg, outdir, runs)
    return write_reports(outdir, runs, args, t_start)


if __name__ == "__main__":
    sys.exit(main())
