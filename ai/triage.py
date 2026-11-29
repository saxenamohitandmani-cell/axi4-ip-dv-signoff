#!/usr/bin/env python3
"""
triage.py - regression failure triage: signatures -> clusters -> next action

Input : the results.json written by scripts/regress.py (or --logs <dir>)
Output: triage.md - one section per failure CLUSTER with
          * how many runs hit it (tests, seeds)
          * the best reproducer (shortest simulated time to the first error)
          * a rule-based first debug step
          * the exact command to rerun it with waves
          * (--llm) an LLM root-cause hypothesis, from the log excerpt + spec

Concepts (docs/09):
  * SIGNATURE   : first error line with run-specific noise removed
                  (hex values, numbers, times, paths) -> same bug, same signature
  * CLUSTERING  : identical signatures are grouped; then near-identical groups
                  are merged with a fuzzy string similarity (difflib ratio)
  * FIRST FAILURE: in a cluster, debug the run whose error happened EARLIEST
                  in sim time - least noise in the waveform.

Usage
  python3 ai/triage.py regress_out/latest/results.json
  python3 ai/triage.py regress_out/latest/results.json --llm --spec docs/01_spec.md
  python3 ai/triage.py --selftest
"""
import argparse
import difflib
import json
import os
import re
import sys

ERROR_RX = re.compile(r"(UVM_(ERROR|FATAL)\s+[^:]+?\(\d+\)|UVM_(ERROR|FATAL) @|\*\* (Error|Fatal)|%Error|Assertion failed|ERROR:)")
SUMMARY_RX = re.compile(r"UVM_(ERROR|FATAL)\s*:\s*\d+\s*$")          # report-summary lines
TIME_RX = re.compile(r"@\s*([0-9.]+)\s*(ns|ps|us)?|Time:\s*([0-9.]+)\s*(ns|ps)|\[(\d+)\]")

# rule-ID prefix -> where to look first (the debug methodology of docs/08)
HINTS = [
    (r"AXI_\w*STABLE",    "Handshake stability broken. Open waves at the failing cycle, find which side dropped VALID or changed payload. TB driver? (clocking block / NBA) or RTL output stage?"),
    (r"AXI_R_LAST|AXI_W_LAST|MON_R", "Beat counting. Compare ARLEN/AWLEN with the beat index in the RTL controller (u_rd_ctrl.beat_q / u_wr_ctrl.beat_q)."),
    (r"AXI_B_ID|AXI_R_ID|DRV_B|DRV_R|MON_B", "ID ordering. Check which ID the RTL latched (id_q) vs. the AW/AR that is at the head of the checker table."),
    (r"AXI_LIVE|watchdog|TIMEOUT|hang", "Hang. Find the channel that stopped (VALID high, READY low forever). Check FIFO full/empty flags and the FSM state at the last activity."),
    (r"AXI_X_|X/Z", "X-propagation. Trace the X back through the fan-in cone to an unreset flop or an uninitialised memory."),
    (r"AXI_\w*(BURST|SIZE|WRAP|4K|FIXED)", "Master legality. The STIMULUS is illegal - a sequence/constraint bug, or an error test forgot to disable chk_master_legal."),
    (r"WB_",              "White-box assertion: the root cause is inside the RTL block named in the rule. This fires closest to the bug - start here."),
    (r"SB_BRESP|SB_RRESP", "Response mismatch. Compare the scoreboard 'cause' with the RTL cause_q for that burst (expected-model or RTL decode bug)."),
    (r"SB_DATA",          "Data mismatch. Note address, beat and lane; find the LAST write to that byte in the log/waves (strobes? wrap/narrow address calc?)."),
    (r"SB_ERR_DATA",      "Error burst returned non-zero data. RTL read-data mux for error bursts."),
    (r"CSR_CHK|SB_CSR",   "Register value mismatch. Check access policy (W1C/RO/self-clear) and set/clear priority in axi4_mem_csr."),
    (r"RAND",             "Randomisation failure: conflicting constraints. Re-run with the same seed and check the knob values printed at the top of the log."),
    (r"NOCFG|NOVIF",      "Configuration database. A config_db set/get path or type mismatch (+UVM_CONFIG_DB_TRACE)."),
]


def normalize(line):
    s = line.strip()
    s = re.sub(r"^#\s*", "", s)                                  # Questa '# ' prefix
    s = re.sub(r"@\s*[0-9.]+\s*(ns|ps|us)?", "@<T>", s)
    s = re.sub(r"\[\d+\]", "[<T>]", s)
    s = re.sub(r"/[\w./-]+/", "<PATH>/", s)
    s = re.sub(r"\(\d+\)", "(<L>)", s)
    s = re.sub(r"\b0x[0-9a-fA-F]+\b", "<HEX>", s)
    s = re.sub(r"\b(?=[0-9a-fA-F]*\d)[0-9a-fA-F]+\b", "<HEX>", s)   # any token with a digit
    s = re.sub(r"\b[0-9a-fA-F]{2}\b", "<HEX>", s)                    # bare data bytes (ff, ab)
    s = re.sub(r"\s+", " ", s)
    return s


def first_error(log_text):
    """Return (raw_line, sim_time_ns or None, line_no) of the first real error."""
    for i, line in enumerate(log_text.splitlines()):
        if SUMMARY_RX.search(line):
            continue
        if ERROR_RX.search(line):
            t = None
            m = TIME_RX.search(line)
            if m:
                if m.group(1):
                    t = float(m.group(1)) * {"ps": 1e-3, "us": 1e3}.get(m.group(2) or "ns", 1.0)
                elif m.group(3):
                    t = float(m.group(3)) * (1e-3 if m.group(4) == "ps" else 1.0)
                elif m.group(5):
                    t = float(m.group(5)) * 1e-3          # Verilator: [ps]
            return line.strip(), t, i
    return None, None, None


def hint_for(sig):
    for rx, h in HINTS:
        if re.search(rx, sig):
            return h
    return "No rule matched. Read the 20 lines BEFORE the first error, then open waves at that time."


def cluster(failures, threshold=0.85):
    groups = {}
    for f in failures:
        groups.setdefault(f["signature"], []).append(f)
    clusters = []                                              # [ [sig, [runs]] ]
    for sig, runs in sorted(groups.items(), key=lambda kv: -len(kv[1])):
        for c in clusters:
            if difflib.SequenceMatcher(None, c[0], sig).ratio() >= threshold:
                c[1].extend(runs)
                break
        else:
            clusters.append([sig, list(runs)])
    return clusters


def excerpt(log_path, line_no, before=25, after=10):
    try:
        lines = open(log_path, errors="replace").read().splitlines()
    except OSError:
        return ""
    a, b = max(0, line_no - before), min(len(lines), line_no + after)
    return "\n".join(lines[a:b])


def load_failures(args):
    runs = []
    if args.results:
        data = json.load(open(args.results))
        base = os.path.dirname(os.path.abspath(args.results))
        for r in data["runs"]:
            if r["status"] != "PASS":
                log = r["log"] if os.path.isabs(r["log"]) else os.path.join(base, r["log"])
                runs.append({"test": r["test"], "seed": r["seed"], "status": r["status"],
                             "log": log, "rerun": r.get("rerun_cmd", "")})
    else:
        for dp, _, fns in os.walk(args.logs):
            for fn in fns:
                if fn.endswith(".log"):
                    runs.append({"test": os.path.basename(dp), "seed": "?", "status": "FAIL",
                                 "log": os.path.join(dp, fn), "rerun": ""})
    out = []
    for r in runs:
        try:
            text = open(r["log"], errors="replace").read()
        except OSError:
            text = ""
        line, t, ln = first_error(text)
        if line is None:
            if r["status"] == "PASS":
                continue
            line = f"{r['status']}: no error line found (crash / timeout / hang?)"
        r.update(first_line=line, time_ns=t, line_no=ln or 0, signature=normalize(line))
        out.append(r)
    return out


def write_report(clusters, args):
    md = ["# Regression triage", ""]
    total = sum(len(c[1]) for c in clusters)
    md.append(f"{total} failing run(s) in {len(clusters)} cluster(s). Debug clusters top-down: "
              "the biggest cluster is usually one bug.\n")
    for idx, (sig, runs) in enumerate(clusters, 1):
        runs.sort(key=lambda r: (r["time_ns"] is None, r["time_ns"] or 0))
        best = runs[0]
        tests = sorted({r["test"] for r in runs})
        md += [f"## Cluster {idx}: {len(runs)} run(s)", "",
               f"**Signature:** `{sig}`", "",
               f"**Tests:** {', '.join(tests)}", "",
               f"**Best reproducer:** {best['test']} seed {best['seed']} "
               f"(first error at {best['time_ns'] if best['time_ns'] is not None else '?'} ns)", "",
               f"**First line:** `{best['first_line']}`", "",
               f"**First debug step:** {hint_for(sig)}", ""]
        if best.get("rerun"):
            md += ["**Reproduce with waves:**", "", "```bash", best["rerun"], "```", ""]
        if args.llm:
            from llm import ask
            spec = open(args.spec).read() if args.spec and os.path.exists(args.spec) else ""
            prompt = (
                "A UVM regression of an AXI4 memory slave IP failed. Propose the 3 most likely root "
                "causes, ranked, and for each: what to look at in the waveform/log to confirm or "
                "reject it, and which RTL or TB file is most likely involved. Be concrete; do not "
                "invent signal names that are not in the log or spec.\n\n"
                f"## Failure signature\n{sig}\n\n## Tests affected\n{', '.join(tests)}\n\n"
                f"## Log excerpt (best reproducer)\n```\n{excerpt(best['log'], best['line_no'])}\n```\n\n"
                + (f"## Specification\n{spec[:60000]}\n" if spec else ""))
            ans = ask(prompt, offline_path=f"triage_prompt_cluster{idx}.txt")
            if ans:
                md += ["### LLM hypotheses (review - may be wrong)", "", ans, ""]
    open(args.out, "w").write("\n".join(md) + "\n")
    print(f"triage: {total} failures -> {len(clusters)} clusters -> {args.out}")


def selftest():
    a = "# UVM_ERROR /x/y/axi4_scoreboard.svh(201) @ 1234 ns: uvm_test_top.env.sb [SB_DATA] addr=00000104 read 5a, expected one of {11 }"
    b = "# UVM_ERROR /p/q/axi4_scoreboard.svh(201) @ 98765 ns: uvm_test_top.env.sb [SB_DATA] addr=00000ab8 read 00, expected one of {ff }"
    c = "# ** Error: AXI_R_STABLE: RVALID dropped or R payload changed before RREADY"
    assert normalize(a) == normalize(b), (normalize(a), normalize(b))
    assert normalize(a) != normalize(c)
    line, t, _ = first_error("UVM_INFO hello\n" + a + "\nUVM_ERROR :    3\n")
    assert line and abs(t - 1234) < 1e-6, (line, t)
    cl = cluster([{"signature": normalize(a)}, {"signature": normalize(b)}, {"signature": normalize(c)}])
    assert len(cl) == 2 and len(cl[0][1]) == 2
    assert "Data mismatch" in hint_for(normalize(a))
    print("triage selftest: OK")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("results", nargs="?", help="results.json from scripts/regress.py")
    ap.add_argument("--logs", help="directory of *.log files (alternative input)")
    ap.add_argument("--out", default="triage.md")
    ap.add_argument("--threshold", type=float, default=0.85, help="fuzzy merge similarity 0..1")
    ap.add_argument("--llm", action="store_true", help="ask Claude for root-cause hypotheses")
    ap.add_argument("--spec", default=os.path.join(os.path.dirname(__file__), "..", "docs", "01_spec.md"))
    ap.add_argument("--selftest", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        return selftest()
    if not args.results and not args.logs:
        ap.error("give results.json or --logs DIR")
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    fails = load_failures(args)
    if not fails:
        print("triage: no failures - nothing to do")
        return 0
    write_report(cluster(fails, args.threshold), args)
    return 0


if __name__ == "__main__":
    sys.exit(main())
