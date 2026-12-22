"""Reproduce a specific failure in an isolated copy. Never edit the checkout."""
import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# Each case must fail for its expected reason. Compiler/tool failures are errors.
CASES = {
    "secded": ("syndrome <= 38", "syndrome < 38", "mask=0080000000"),
    "axis_packet_mux": ("grant + 2'd1", "grant + 2'd2", "beat mismatch"),
    "async_fifo": ("rbin + 1'b1;", "rbin + 5'd2;", "ordering/data error"),
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("lab", choices=CASES)
    lab = parser.parse_args().lab
    before, after, signature = CASES[lab]
    output = ROOT / "sim_out" / "debug"
    output.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix=f"{lab}-", dir=output))
    source = work / "projects"
    shutil.copytree(ROOT / "projects" / lab, source / lab)
    shutil.copyfile(ROOT / "projects" / "Makefile", source / "Makefile")
    rtl = source / lab / "rtl" / f"{lab}.sv"
    original = rtl.read_text()
    if original.count(before) != 1:
        raise SystemExit("RTL changed. Check the lab mutation before running.")
    rtl.write_text(original.replace(before, after))
    log = work / "run.log"
    print(f"Isolated lab at {work}\nBuilding seed 1, see {log}", flush=True)
    with log.open("w") as stream:
        result = subprocess.run(["make", "-C", str(source), lab, "SEEDS=1", "WAVES=1"],
                                stdout=stream, stderr=subprocess.STDOUT, timeout=300)
    lines = log.read_text().splitlines()
    print("\n".join(lines[-10:]))
    if result.returncode == 0 or not any(signature in line for line in lines):
        raise SystemExit("Expected diagnostic missing. Inspect run.log.")
    print("EXPECTED FAILURE reproduced. Inspect the trace, fix the copy and rerun:")
    print(f"make -C {source} {lab} SEEDS=1 WAVES=1")


if __name__ == "__main__":
    main()
