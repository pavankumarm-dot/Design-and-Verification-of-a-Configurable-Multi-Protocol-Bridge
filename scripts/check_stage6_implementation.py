"""Validate native implementation reports and compare the design phases."""
import csv
from pathlib import Path
import re
import sys


def timing(text):
    lines = [line.split() for line in text.splitlines()
             if re.match(r"^bridge_clk\s+[-+]?[0-9]+\.[0-9]+\s+[-+]?[0-9]+\.[0-9]+\s+\d+", line)]
    if len(lines)!=1 or len(lines[0])<9:
        raise ValueError("Missing or malformed reference-clock timing row")
    _, setup, tns, setup_fail, _, hold, ths, hold_fail, *_ = lines[0]
    return float(setup), float(tns), int(setup_fail), float(hold), float(ths), int(hold_fail)


def route_status(text):
    def count(label):
        hit = re.search(re.escape(label) + r"[.\s]*:\s*(\d+)", text, re.I)
        if not hit:
            raise ValueError("Missing route status count " + label)
        return int(hit[1])

    nets = count("# of routable nets")
    if nets <= 0 or count("# of fully routed nets") != nets or count("# of nets with routing errors") != 0:
        raise ValueError("Incomplete or invalid routing")
    return nets


def resources(text):
    names = ("Slice LUTs", "Slice Registers", "LUT as Memory", "Block RAM Tile", "DSPs", "BUFGCTRL")
    result = []
    for name in names:
        match = re.search(r"^\|\s*" + re.escape(name) + r"\*?\s*\|\s*(\d+)", text, re.M)
        if not match:
            raise ValueError("Missing utilization metric " + name)
        result.append(int(match[1]))
    return result


def gate(path):
    nets = route_status((path / "route_status.rpt").read_text())
    routed = timing((path / "routed_timing_summary.rpt").read_text())
    if routed[0] < 0 or routed[3] < 0 or any(routed[i]!=0 for i in (1,2,4,5)):
        raise ValueError(f"Internal timing rejected: {routed}")
    return nets


def main():
    path, output = map(Path, sys.argv[1:])
    nets = gate(path)
    phases = []
    for phase in ("synthesized","optimized","placed","routed"):
        t = timing((path/f"{phase}_timing_summary.rpt").read_text())
        r = resources((path/f"{phase}_utilization.rpt").read_text())
        phases.append((phase,"routed" if phase=="routed" else "estimated",*r,*t))
    header = ("Phase","TimingBasis","LUT","FF","LUTRAM","BRAM","DSP","BUFG","WNS","TNS","SetupFail","WHS","THS","HoldFail")
    for file, rows in (("implementation_phase_comparison.csv", phases), ("resource_comparison.csv", (phases[0],phases[-1]))):
        with (output/file).open("w",newline="") as f:
            writer = csv.writer(f); writer.writerow(header); writer.writerows(rows)
    print(f"Route/timing gate passed for {nets} routable nets")


if __name__=="__main__":
    main()
