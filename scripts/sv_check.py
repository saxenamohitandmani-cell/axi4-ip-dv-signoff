#!/usr/bin/env python3
"""
sv_check.py - license-free full SystemVerilog/UVM compile + elaboration check
using slang (pip install pyslang).

Why: catching syntax / type / elaboration errors in CI *without* a Questa
license. It does not simulate - it is the "does it compile?" gate.

Usage
  python3 scripts/sv_check.py --uvm-home /path/to/uvm-core/src            # UVM TB
  python3 scripts/sv_check.py --filelist tb/smoke/smoke.f --top tb_smoke  # smoke TB

UVM source: https://github.com/accellera-official/uvm-core  (src/ directory)
"""
import argparse
import os
import sys


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--filelist", default=os.path.join(root, "tb/uvm/uvm_tb.f"))
    ap.add_argument("--top", default="tb_top")
    ap.add_argument("--uvm-home", default=os.environ.get("UVM_HOME", ""),
                    help="directory that contains uvm_pkg.sv (env UVM_HOME)")
    ap.add_argument("-D", dest="defines", action="append", default=[])
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()

    try:
        from pyslang import driver
    except ImportError:
        print("pyslang not installed:  pip install pyslang", file=sys.stderr)
        return 2

    os.environ.setdefault("PROJ_ROOT", root)
    cmd = ["slang", "--top", args.top, "--timescale", "1ns/1ps", "-f", args.filelist]
    if args.uvm_home:
        uvm = args.uvm_home
        cmd = ["slang", "-I", uvm, os.path.join(uvm, "uvm_pkg.sv"), "-DUVM_NO_DPI"] + cmd[1:]
    for d in args.defines:
        cmd.append("-D" + d)
    # UVM library code itself is not ours to fix: silence its warnings
    cmd += ["-Wno-unknown-escape-code", "-Wno-unused", "-Wno-width-trunc", "-Wno-width-expand",
            "-Wno-implicit-conv", "-Wno-sign-conversion"]

    d = driver.Driver()
    d.addStandardArgs()
    if not d.parseCommandLine(" ".join(cmd), driver.CommandLineOptions()):
        return 2
    if not d.processOptions():
        return 2
    if not d.parseAllSources():
        print("PARSE FAILED")
        return 1
    comp = d.createCompilation()
    d.reportCompilation(comp, args.quiet)
    n_err = d.diagEngine.numErrors
    print(f"\nsv_check: {n_err} error(s), top '{args.top}'")
    return 0 if n_err == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
